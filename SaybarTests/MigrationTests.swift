import Foundation
import Testing
@testable import Saybar

struct MigrationTests {
    @Test func freshDatabaseIsAtLatestVersion() throws {
        let store = try NoteStore.inMemory()
        #expect(try store.db.userVersion() == Migrations.latestVersion)
        #expect(Migrations.latestVersion >= 1)
    }

    @Test func createsEveryTableFromTheDataModel() throws {
        let store = try NoteStore.inMemory()
        let tables = try store.db.query("SELECT name FROM sqlite_master WHERE type = 'table'", []) { $0.string(0) }
        for table in ["note", "category", "note_category", "link", "correction"] {
            #expect(tables.contains(table), "missing table \(table)")
        }
    }

    @Test func migratingTwiceIsHarmless() throws {
        let connection = try SQLiteConnection.inMemory()
        try Migrations.migrate(connection)
        try connection.run("INSERT INTO note (id, text, created_at, updated_at, source) VALUES ('a', 'kept', 0, 0, 'typed')")
        try Migrations.migrate(connection)
        #expect(try connection.scalarInt("SELECT COUNT(*) FROM note") == 1)
    }

    @Test func refusesADatabaseFromANewerBuild() throws {
        let connection = try SQLiteConnection.inMemory()
        try connection.setUserVersion(Migrations.latestVersion + 1)
        #expect(throws: Migrations.NewerSchemaError.self) {
            try Migrations.migrate(connection)
        }
    }

    @Test func reopeningAFileKeepsNotes() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "taptonote-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let id: UUID
        do {
            let store = try NoteStore(connection: SQLiteConnection(path: url.path(percentEncoded: false)))
            id = try store.createNote(text: "Survives a restart", source: .typed).id
        }
        let reopened = try NoteStore(connection: SQLiteConnection(path: url.path(percentEncoded: false)))
        #expect(try reopened.note(id: id)?.text == "Survives a restart")
    }
}
