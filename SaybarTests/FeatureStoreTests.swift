import Foundation
import Testing
@testable import Saybar

struct FeatureStoreTests {
    let store: NoteStore

    init() throws {
        store = try NoteStore.inMemory()
    }

    @Test func migratesAVersionOneDatabaseToTheLatest() throws {
        let connection = try SQLiteConnection.inMemory()
        try connection.execute(try #require(Migrations.steps.first?.sql))
        try connection.setUserVersion(1)
        try connection.run("INSERT INTO note (id, text, created_at, updated_at, source) VALUES ('a', 'old note', 0, 0, 'typed')")
        let migrated = try NoteStore(connection: connection)
        #expect(try migrated.db.userVersion() == Migrations.latestVersion)
        #expect(try migrated.notesMissingFeatures().map(\.text) == ["old note"])
    }

    @Test func featuresRoundTrip() throws {
        let note = try store.createNote(text: "Hotels in Lisbon", source: .typed)
        try store.setFeatures(TextFeatures(embedding: [0.5, -1], keywords: ["lisbon", "hotel"]), for: note.id)
        let fetched = try #require(try store.note(id: note.id))
        #expect(fetched.embedding == [0.5, -1])
        #expect(Set(fetched.keywords ?? []) == ["lisbon", "hotel"])
        #expect(try store.notesMissingFeatures().isEmpty)
    }

    @Test func featureRecordsCarryThePrimaryCategoryAndSkipDeletedNotes() throws {
        let filed = try store.createNote(text: "Flights", source: .typed)
        let inbox = try store.createNote(text: "Milk", source: .typed)
        let deleted = try store.createNote(text: "Gone", source: .typed)
        let travel = try store.createCategory(named: "Travel", createdBy: .ai)
        try store.applySorting(noteID: filed.id, primary: travel.id, secondary: [])
        for note in [filed, inbox, deleted] {
            try store.setFeatures(TextFeatures(embedding: nil, keywords: ["x"]), for: note.id)
        }
        try store.moveToRecentlyDeleted(deleted.id)

        let records = try store.featureRecords()
        #expect(records.count == 2)
        #expect(records.first { $0.noteID == filed.id }?.primaryCategoryID == travel.id)
        #expect(records.first { $0.noteID == inbox.id }?.primaryCategoryID == nil)
    }

    @Test func correctionExamplesAreRecentOncePerNoteAndSkipInbox() throws {
        let shopping = try store.createCategory(named: "Shopping", createdBy: .user)
        let family = try store.createCategory(named: "Family", createdBy: .user)
        let tripod = try store.createNote(text: "Buy a tripod", source: .typed)
        let present = try store.createNote(text: "Present for Anika", source: .typed)
        let unsure = try store.createNote(text: "Something", source: .typed)
        let start = Date(timeIntervalSince1970: 1_000)
        try store.refile(noteID: tripod.id, to: family.id, at: start)
        try store.refile(noteID: tripod.id, to: shopping.id, at: start.addingTimeInterval(1))
        try store.refile(noteID: present.id, to: family.id, at: start.addingTimeInterval(2))
        try store.refile(noteID: unsure.id, to: shopping.id, at: start.addingTimeInterval(3))
        try store.refile(noteID: unsure.id, to: nil, at: start.addingTimeInterval(4))

        let examples = try store.correctionExamples()
        #expect(examples.map(\.text) == ["Something", "Present for Anika", "Buy a tripod"])
        #expect(examples.map(\.category) == ["Shopping", "Family", "Shopping"])
    }

    @Test func countsSuggestedLinksPerNote() throws {
        let a = try store.createNote(text: "a", source: .typed)
        let b = try store.createNote(text: "b", source: .typed)
        let c = try store.createNote(text: "c", source: .typed)
        try store.suggestLink(between: a.id, and: b.id, score: 0.5)
        try store.suggestLink(between: a.id, and: c.id, score: 0.5)
        try store.confirmLink(a.id, c.id)
        let counts = try store.suggestedLinkCounts()
        #expect(counts[a.id] == 1)
        #expect(counts[b.id] == 1)
        #expect(counts[c.id] == nil)
    }
}
