import Foundation
import Testing
@testable import Saybar

struct NoteStoreTests {
    let store: NoteStore

    init() throws {
        store = try NoteStore.inMemory()
    }

    @Test func createdNoteCanBeReadBack() throws {
        let note = try store.createNote(text: "Buy a tripod", source: .typed)
        let fetched = try #require(try store.note(id: note.id))
        #expect(fetched.text == "Buy a tripod")
        #expect(fetched.source == .typed)
        #expect(fetched.deletedAt == nil)
        #expect(fetched.embedding == nil)
    }

    @Test func notesComeNewestFirst() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        try store.createNote(text: "first", source: .typed, at: start)
        try store.createNote(text: "second", source: .voice, at: start.addingTimeInterval(10))
        try store.createNote(text: "third", source: .typed, at: start.addingTimeInterval(20))
        #expect(try store.notes().map(\.text) == ["third", "second", "first"])
    }

    @Test func newNoteIsInInbox() throws {
        let note = try store.createNote(text: "Unsorted", source: .typed)
        #expect(try store.primaryCategory(of: note.id) == nil)
        #expect(try store.assignments(for: note.id).isEmpty)
    }

    @Test func editingTextUpdatesTimestamp() throws {
        let created = Date(timeIntervalSince1970: 1_000)
        let note = try store.createNote(text: "draft", source: .typed, at: created)
        try store.updateText(of: note.id, to: "final", at: created.addingTimeInterval(60))
        let fetched = try #require(try store.note(id: note.id))
        #expect(fetched.text == "final")
        #expect(fetched.updatedAt == created.addingTimeInterval(60))
        #expect(fetched.createdAt == created)
    }

    @Test func embeddingRoundTrips() throws {
        let note = try store.createNote(text: "vector", source: .typed)
        let vector: [Float] = [0.25, -1.5, 3.0, 0]
        try store.setEmbedding(vector, for: note.id)
        #expect(try store.note(id: note.id)?.embedding == vector)
    }

    @Test func recentlyDeletedHidesAndRestores() throws {
        let note = try store.createNote(text: "oops", source: .typed)
        try store.moveToRecentlyDeleted(note.id)
        #expect(try store.notes().isEmpty)
        #expect(try store.deletedNotes().map(\.id) == [note.id])
        try store.restore(note.id)
        #expect(try store.notes().map(\.id) == [note.id])
        #expect(try store.deletedNotes().isEmpty)
    }

    @Test func purgeRemovesOnlyOldDeletedNotes() throws {
        let now = Date(timeIntervalSince1970: 100 * 86_400)
        let old = try store.createNote(text: "old", source: .typed)
        let recent = try store.createNote(text: "recent", source: .typed)
        let live = try store.createNote(text: "live", source: .typed)
        try store.moveToRecentlyDeleted(old.id, at: now.addingTimeInterval(-31 * 86_400))
        try store.moveToRecentlyDeleted(recent.id, at: now.addingTimeInterval(-2 * 86_400))
        let removed = try store.purgeRecentlyDeleted(olderThan: now.addingTimeInterval(-30 * 86_400))
        #expect(removed == 1)
        #expect(try store.note(id: old.id) == nil)
        #expect(try store.note(id: recent.id) != nil)
        #expect(try store.note(id: live.id) != nil)
    }

    @Test func permanentDeleteRemovesEverythingAttached() throws {
        let note = try store.createNote(text: "undo me", source: .typed)
        let other = try store.createNote(text: "neighbour", source: .typed)
        let ideas = try store.createCategory(named: "Ideas", createdBy: .ai)
        try store.applySorting(noteID: note.id, primary: ideas.id, secondary: [])
        try store.suggestLink(between: note.id, and: other.id, score: 0.8)
        try store.deletePermanently(note.id)
        #expect(try store.note(id: note.id) == nil)
        #expect(try store.assignments(for: note.id).isEmpty)
        #expect(try store.links(for: other.id, includeDismissed: true).isEmpty)
        #expect(try store.category(id: ideas.id) != nil)
    }

    @Test func writesBumpRevision() throws {
        let before = store.revision
        try store.createNote(text: "change", source: .typed)
        #expect(store.revision > before)
    }
}
