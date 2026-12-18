import AppKit
import Observation
import os

protocol ToastPresenting: AnyObject {
    func toastsDidChange(isEmpty: Bool, added: Bool)
}

/// Owns the visible toasts: their order, lifetimes and actions.
@Observable
final class ToastCenter {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "Toast")

    /// Oldest first.
    private(set) var toasts: [ToastItem] = []

    @ObservationIgnored weak var presenter: ToastPresenting?
    /// Opens a note in the Notes window.
    @ObservationIgnored var onOpenNote: ((UUID) -> Void)?
    @ObservationIgnored private let store: NoteStore
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let sounds: SoundPlayer
    @ObservationIgnored private var expiryTasks: [ToastItem.ID: Task<Void, Never>] = [:]

    init(store: NoteStore, preferences: Preferences, sounds: SoundPlayer) {
        self.store = store
        self.preferences = preferences
        self.sounds = sounds
    }

    // MARK: Showing

    func show(note: Note, chip: ChipState) {
        add(ToastItem(noteID: note.id, text: note.text, chip: chip, timer: newTimer()))
        announce(chip == .sorting ? Strings.Toast.announcementSaved(note.text) : Strings.Toast.announcement(chip.name, note.text))
    }

    /// Sorting and linking are done. The chip only changes if the user hasn't changed it meanwhile.
    func finishSorting(forNote noteID: UUID, chip: ChipState, related: RelatedNote?) {
        guard let index = toasts.firstIndex(where: { $0.noteID == noteID }) else { return }
        if toasts[index].chip == .sorting {
            toasts[index].chip = chip
            if case .filed(let category) = chip {
                announce(Strings.Toast.filedUnder(category.displayName))
            }
        }
        toasts[index].related = related
    }

    func showMessage(_ text: String, action: ToastAction? = nil) {
        add(ToastItem(noteID: nil, text: text, chip: .inbox, timer: newTimer(), action: action))
        announce(text)
    }

    /// Updates the chip once sorting finishes.
    func updateChip(forNote noteID: UUID, to chip: ChipState) {
        guard let index = toasts.firstIndex(where: { $0.noteID == noteID }) else { return }
        toasts[index].chip = chip
    }

    func setRelated(_ related: RelatedNote?, forNote noteID: UUID) {
        guard let index = toasts.firstIndex(where: { $0.noteID == noteID }) else { return }
        toasts[index].related = related
    }

    // MARK: Actions

    func dismiss(_ id: ToastItem.ID) {
        guard toasts.contains(where: { $0.id == id }) else { return }
        remove(id)
        presenter?.toastsDidChange(isEmpty: toasts.isEmpty, added: false)
    }

    /// Deletes the note the toast belongs to. Undo means it was never saved.
    func undo(_ id: ToastItem.ID) {
        guard let noteID = item(id)?.noteID else { return }
        do {
            try store.deletePermanently(noteID)
        } catch {
            Self.log.error("Undo failed: \(String(describing: error))")
            return
        }
        sounds.play(.captureCancelled)
        dismiss(id)
        announce(Strings.Toast.removed)
    }

    func openNote(_ noteID: UUID) {
        onOpenNote?(noteID)
    }

    func categories() -> [Category] {
        do {
            return try store.categories()
        } catch {
            Self.log.error("Could not read categories: \(String(describing: error))")
            return []
        }
    }

    /// The user re-files the note from the chip. `nil` moves it to Inbox.
    func refile(_ id: ToastItem.ID, to categoryID: UUID?) {
        guard let noteID = item(id)?.noteID else { return }
        do {
            try store.refile(noteID: noteID, to: categoryID)
            let category = try categoryID.flatMap { try store.category(id: $0) }
            updateChip(forNote: noteID, to: category.map(ChipState.filed) ?? .inbox)
            sounds.play(.noteRefiled)
            announce(Strings.Toast.filedUnder(category?.name ?? Strings.Toast.inbox))
        } catch {
            Self.log.error("Re-file failed: \(String(describing: error))")
        }
    }

    func createCategory(_ id: ToastItem.ID, named name: String) {
        do {
            let category = try store.createCategory(named: name, createdBy: .user)
            refile(id, to: category.id)
        } catch {
            Self.log.error("Create category failed: \(String(describing: error))")
        }
    }

    // MARK: Lifetime

    func pause(_ id: ToastItem.ID, for reason: ToastPauseReason) {
        guard let index = toasts.firstIndex(where: { $0.id == id }) else { return }
        let wasRunning = toasts[index].pauseReasons.isEmpty
        toasts[index].pauseReasons.insert(reason)
        guard wasRunning else { return }
        toasts[index].timer.pause(at: .now)
        expiryTasks.removeValue(forKey: id)?.cancel()
    }

    func resume(_ id: ToastItem.ID, for reason: ToastPauseReason) {
        guard let index = toasts.firstIndex(where: { $0.id == id }) else { return }
        guard toasts[index].pauseReasons.remove(reason) != nil, toasts[index].pauseReasons.isEmpty else { return }
        toasts[index].timer.resume(at: .now)
        scheduleExpiry(id)
    }

    // MARK: Private

    private func newTimer() -> ToastTimer {
        ToastTimer(duration: preferences.toastDuration, start: .now)
    }

    private func item(_ id: ToastItem.ID) -> ToastItem? {
        toasts.first { $0.id == id }
    }

    private func add(_ item: ToastItem) {
        toasts.append(item)
        while toasts.count > Tokens.Timing.maxVisibleToasts {
            remove(toasts[0].id)
        }
        scheduleExpiry(item.id)
        presenter?.toastsDidChange(isEmpty: false, added: true)
    }

    private func remove(_ id: ToastItem.ID) {
        expiryTasks.removeValue(forKey: id)?.cancel()
        toasts.removeAll { $0.id == id }
    }

    private func scheduleExpiry(_ id: ToastItem.ID) {
        expiryTasks.removeValue(forKey: id)?.cancel()
        guard let item = item(id) else { return }
        let delay = item.timer.remaining(at: .now)
        expiryTasks[id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.expire(id)
        }
    }

    private func expire(_ id: ToastItem.ID) {
        guard let item = item(id), item.pauseReasons.isEmpty else { return }
        if item.timer.isExpired(at: .now) {
            dismiss(id)
        } else {
            scheduleExpiry(id)
        }
    }

    private func announce(_ message: String) {
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [
                .announcement: message,
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ]
        )
    }
}
