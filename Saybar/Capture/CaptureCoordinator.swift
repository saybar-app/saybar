import AppKit
import os

/// Turns captured text into a saved note and shows the toast. Saving always comes first;
/// anything slower (sorting, linking) runs afterwards and never blocks capture.
final class CaptureCoordinator {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "Capture")

    private let store: NoteStore
    private let toasts: ToastCenter
    private let sounds: SoundPlayer
    private let processor: NoteProcessor
    private var savedObservers: [(Note) -> Void] = []

    /// Called after every successful save: the menu-bar blink and onboarding's "Try it" step.
    func onNoteSaved(_ observer: @escaping (Note) -> Void) {
        savedObservers.append(observer)
    }

    init(store: NoteStore, toasts: ToastCenter, sounds: SoundPlayer, processor: NoteProcessor) {
        self.store = store
        self.toasts = toasts
        self.sounds = sounds
        self.processor = processor
    }

    /// Called when a capture begins, so sorting is ready by the time the note is saved.
    func captureStarted() {
        processor.prewarm()
    }

    /// - Returns: whether the capture field can close. It always can: on failure the text is
    ///   put on the clipboard so it is not lost.
    @discardableResult
    func saveTyped(_ text: String) -> Bool {
        save(text, source: .typed)
        return true
    }

    /// Saves a finished voice note. Empty transcripts never reach here.
    func saveVoice(_ text: String) {
        save(text, source: .voice)
    }

    private func save(_ text: String, source: NoteSource) {
        do {
            let note = try store.createNote(text: text, source: source)
            sounds.play(.noteSaved)
            toasts.show(note: note, chip: .sorting)
            savedObservers.forEach { $0(note) }
            Task {
                let outcome = await processor.process(note)
                toasts.finishSorting(forNote: note.id, chip: outcome.chip, related: outcome.related)
            }
        } catch {
            Self.log.error("Save failed: \(String(describing: error))")
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            toasts.showMessage(Strings.Capture.saveFailed)
        }
    }
}
