import Foundation
import Observation
import os

/// Everything the Notes window shows, loaded from the store, and the user's actions on it.
@Observable
final class NotesModel {
    enum Scope: Hashable {
        case allNotes
        case inbox
        case category(UUID)
        case recentlyDeleted
    }

    enum Mode: Hashable {
        case list
        case graph
    }

    struct RelatedItem: Identifiable {
        let note: Note
        let category: Category?
        let reason: String
        let isSuggestion: Bool
        var id: UUID { note.id }
    }

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "NotesWindow")

    /// Changing page closes the open note; `reveal` picks the page first, then the note.
    var scope: Scope = .allNotes {
        didSet {
            if scope != oldValue { selectedNoteID = nil }
        }
    }
    var mode: Mode = .list
    var searchText = ""
    var selectedNoteID: UUID?
    /// The graph's "Show All Suggestions" switch; remembered between launches.
    var showsAllSuggestions = UserDefaults.standard.bool(forKey: "graphShowsAllSuggestions") {
        didSet { UserDefaults.standard.set(showsAllSuggestions, forKey: "graphShowsAllSuggestions") }
    }

    /// Bumped when the user asks to edit the open note (Return in the list).
    private(set) var editRequest = 0

    private(set) var notes: [Note] = []
    private(set) var deletedNotes: [Note] = []
    private(set) var categories: [Category] = []
    private(set) var categoriesByID: [UUID: Category] = [:]
    private(set) var assignmentsByNote: [UUID: [NoteCategory]] = [:]
    private(set) var links: [Link] = []

    /// Plays one of the app's sounds; set by the app delegate.
    @ObservationIgnored var playSound: ((SoundEffect) -> Void)?
    @ObservationIgnored let store: NoteStore
    @ObservationIgnored private let processor: NoteProcessor
    @ObservationIgnored private var similarity = Similarity(corpus: [])
    @ObservationIgnored private var notesByID: [UUID: Note] = [:]
    @ObservationIgnored private var loadedRevision = -1
    /// Where each graph node settled last time, so the graph doesn't reshuffle between visits.
    @ObservationIgnored private(set) var graphPositions: [GraphNodeID: SIMD2<Double>] = [:]

    init(store: NoteStore, processor: NoteProcessor) {
        self.store = store
        self.processor = processor
    }

    // MARK: Loading

    func reloadIfNeeded() {
        guard store.revision != loadedRevision else { return }
        reload()
    }

    func reload() {
        do {
            notes = try store.notes()
            deletedNotes = try store.deletedNotes()
            categories = try store.categories()
            assignmentsByNote = Dictionary(grouping: try store.allAssignments(), by: \.noteID)
            links = try store.activeLinks()
        } catch {
            Self.log.error("Reload failed: \(String(describing: error))")
        }
        categoriesByID = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0) })
        notesByID = Dictionary(uniqueKeysWithValues: (notes + deletedNotes).map { ($0.id, $0) })
        similarity = Similarity(corpus: notes.map { TextFeatures(embedding: $0.embedding, keywords: Set($0.keywords ?? [])) })
        loadedRevision = store.revision
        if let selectedNoteID, !notes.contains(where: { $0.id == selectedNoteID }) {
            self.selectedNoteID = nil
        }
    }

    func purgeExpired(now: Date = .now) {
        let cutoff = Calendar.current.date(byAdding: .day, value: -Tokens.Timing.recentlyDeletedDays, to: now) ?? now
        perform { try store.purgeRecentlyDeleted(olderThan: cutoff) }
    }

    // MARK: What to show

    var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Notes in the chosen scope, newest first. A search looks across every note.
    var visibleNotes: [Note] {
        if isSearching { return NoteSearch.filter(notes, query: searchText) }
        return notes(in: scope)
    }

    var sections: [DaySection] {
        DaySections.group(visibleNotes, now: .now)
    }

    func notes(in scope: Scope) -> [Note] {
        switch scope {
        case .allNotes: notes
        case .inbox: notes.filter { primaryCategory(of: $0.id) == nil }
        case .category(let id): notes.filter { note in assignmentsByNote[note.id]?.contains { $0.categoryID == id } == true }
        case .recentlyDeleted: deletedNotes
        }
    }

    func count(_ scope: Scope) -> Int {
        notes(in: scope).count
    }

    func note(_ id: UUID) -> Note? {
        notesByID[id]
    }

    var selectedNote: Note? {
        selectedNoteID.flatMap { id in notes.first { $0.id == id } }
    }

    func primaryCategory(of noteID: UUID) -> Category? {
        assignmentsByNote[noteID]?.first(where: \.isPrimary).flatMap { categoriesByID[$0.categoryID] }
    }

    /// Primary first, then the others by name.
    func categories(of noteID: UUID) -> [Category] {
        let assignments = assignmentsByNote[noteID] ?? []
        return assignments
            .sorted { ($0.isPrimary ? 0 : 1, categoriesByID[$0.categoryID]?.name ?? "") < ($1.isPrimary ? 0 : 1, categoriesByID[$1.categoryID]?.name ?? "") }
            .compactMap { categoriesByID[$0.categoryID] }
    }

    func related(to noteID: UUID) -> [RelatedItem] {
        guard let note = notesByID[noteID] else { return [] }
        let keywords = Set(note.keywords ?? [])
        // Reason lines name only distinctive words; see `Similarity.sharedKeywords`.
        return links
            .filter { $0.noteAID == noteID || $0.noteBID == noteID }
            .sorted { ($0.status == .confirmed ? 1 : 0, $0.score ?? 0) > ($1.status == .confirmed ? 1 : 0, $1.score ?? 0) }
            .compactMap { link in
                let otherID = link.other(than: noteID)
                guard let other = notes.first(where: { $0.id == otherID }) else { return nil }
                let shared = similarity.sharedKeywords(keywords, Set(other.keywords ?? []))
                return RelatedItem(
                    note: other,
                    category: primaryCategory(of: otherID),
                    reason: RelationReason.text(for: link, sharedKeywords: shared, otherNoteText: other.text),
                    isSuggestion: link.status == .suggested
                )
            }
    }

    var title: String {
        if isSearching { return Strings.Notes.results }
        switch scope {
        case .allNotes: return Strings.Notes.allNotes
        case .inbox: return Strings.Toast.inbox
        case .category(let id): return categoriesByID[id]?.displayName ?? Strings.Notes.allNotes
        case .recentlyDeleted: return Strings.Notes.recentlyDeleted
        }
    }

    /// The count beside the big title: what the page shows.
    var headerCount: Int {
        scope == .recentlyDeleted && !isSearching ? deletedNotes.count : visibleNotes.count
    }

    // MARK: Scene

    /// Each category's colour and size, for the scene's blooms.
    var sceneCategories: [SceneCategory] {
        categories.map { SceneCategory(colorIndex: $0.colorIndex, noteCount: count(.category($0.id))) }
    }

    /// The colour the scene leans toward while a category is open.
    var sceneFocus: Int? {
        guard !isSearching, case .category(let id) = scope else { return nil }
        return categoriesByID[id]?.colorIndex
    }

    var emptyMessage: String {
        if isSearching { return Strings.Notes.noMatches(searchText.trimmingCharacters(in: .whitespacesAndNewlines)) }
        switch scope {
        case .allNotes: return Strings.Notes.emptyAllNotes
        case .inbox: return Strings.Notes.emptyInbox
        case .category: return Strings.Notes.emptyCategory
        case .recentlyDeleted: return Strings.Notes.emptyRecentlyDeleted
        }
    }

    // MARK: Graph

    /// The visible notes as a graph: their categories as hubs and their links.
    var graphData: GraphData {
        GraphBuilder.build(notes: visibleNotes, categories: categories, assignments: assignmentsByNote, links: links)
    }

    func rememberGraphPositions(_ positions: [SIMD2<Double>], for data: GraphData) {
        for (node, position) in zip(data.nodes, positions) {
            graphPositions[node.id] = position
        }
    }

    /// Clicking a hub filters to its category.
    func showCategory(_ id: UUID) {
        searchText = ""
        scope = .category(id)
    }

    /// Dragging one note onto another links them.
    func linkNotes(_ first: UUID, _ second: UUID) {
        guard first != second else { return }
        perform { try store.linkByUser(first, second) }
    }

    // MARK: Navigation

    /// Shows a note, switching to All Notes if the current view hides it.
    func reveal(_ noteID: UUID) {
        reloadIfNeeded()
        if deletedNotes.contains(where: { $0.id == noteID }) {
            scope = .recentlyDeleted
            searchText = ""
            return
        }
        if !visibleNotes.contains(where: { $0.id == noteID }) {
            scope = .allNotes
            searchText = ""
        }
        selectedNoteID = noteID
    }

    // MARK: Editing a note

    func saveText(_ text: String, for noteID: UUID) {
        guard let current = notesByID[noteID], current.text != text else { return }
        perform { try store.updateText(of: noteID, to: text) }
        Task { await processor.noteEdited(noteID) }
    }

    func addCategory(_ categoryID: UUID, to noteID: UUID) {
        perform { try store.addCategory(categoryID, toNote: noteID) }
    }

    func removeCategory(_ categoryID: UUID, from noteID: UUID) {
        perform { try store.removeCategory(categoryID, fromNote: noteID) }
    }

    func createCategory(named name: String, addingTo noteID: UUID? = nil) {
        perform {
            let category = try store.createCategory(named: name, createdBy: .user)
            if let noteID { try store.addCategory(category.id, toNote: noteID) }
        }
    }

    func moveToRecentlyDeleted(_ noteID: UUID) {
        perform { try store.moveToRecentlyDeleted(noteID) }
        if selectedNoteID == noteID { selectedNoteID = nil }
    }

    /// Return in the list: open the first note, or start editing the open one.
    func openOrEditSelection() {
        if selectedNoteID == nil {
            selectedNoteID = visibleNotes.first?.id
        } else {
            editRequest += 1
        }
    }

    /// The note `offset` places from the open one in the list's order (arrow keys).
    func selectNeighbour(_ offset: Int) {
        let notes = visibleNotes
        guard !notes.isEmpty else { return }
        guard let current = selectedNoteID, let index = notes.firstIndex(where: { $0.id == current }) else {
            selectedNoteID = notes.first?.id
            return
        }
        selectedNoteID = notes[min(max(index + offset, 0), notes.count - 1)].id
    }

    func deleteSelectedNote() {
        guard let selectedNoteID else { return }
        moveToRecentlyDeleted(selectedNoteID)
    }

    func restore(_ noteID: UUID) {
        perform { try store.restore(noteID) }
    }

    func deletePermanently(_ noteID: UUID) {
        perform { try store.deletePermanently(noteID) }
    }

    func emptyRecentlyDeleted() {
        for note in deletedNotes {
            perform { try store.deletePermanently(note.id) }
        }
    }

    func daysUntilRemoval(of note: Note, now: Date = .now) -> Int {
        guard let deletedAt = note.deletedAt,
              let removal = Calendar.current.date(byAdding: .day, value: Tokens.Timing.recentlyDeletedDays, to: deletedAt) else { return 0 }
        return max(1, Calendar.current.dateComponents([.day], from: now, to: removal).day ?? 0)
    }

    // MARK: Links

    func confirmLink(between noteID: UUID, and otherID: UUID) {
        perform { try store.confirmLink(noteID, otherID) }
    }

    func removeLink(between noteID: UUID, and otherID: UUID) {
        perform { try store.removeLink(noteID, otherID) }
    }

    // MARK: Categories

    /// - Throws: `CategoryNameTakenError` so the window can offer a merge instead.
    func renameCategory(_ id: UUID, to name: String) throws {
        try store.renameCategory(id, to: name)
        reloadIfNeeded()
    }

    func setColor(_ index: Int, forCategory id: UUID) {
        perform { try store.setColor(index, forCategory: id) }
    }

    func mergeCategory(_ source: UUID, into target: UUID) {
        perform { try store.mergeCategory(source, into: target) }
        if scope == .category(source) { scope = .category(target) }
    }

    func deleteCategory(_ id: UUID) {
        perform { try store.deleteCategory(id) }
        if scope == .category(id) { scope = .inbox }
    }

    // MARK: Private

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            Self.log.error("Action failed: \(String(describing: error))")
        }
        reloadIfNeeded()
    }
}
