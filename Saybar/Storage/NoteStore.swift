import Foundation
import Observation

/// The app's single source of truth for notes, categories, links and corrections.
/// Lives on the main actor; every call is a short local SQLite operation.
@Observable
final class NoteStore {
    /// Bumped after every write so views can refresh.
    private(set) var revision = 0

    @ObservationIgnored let db: SQLiteConnection
    /// The database file, or a temporary path for an in-memory store.
    @ObservationIgnored let location: URL

    init(connection: SQLiteConnection, location: URL = FileManager.default.temporaryDirectory) throws {
        db = connection
        self.location = location
        try Migrations.migrate(db)
    }

    static func openDefault() throws -> NoteStore {
        let url = try StoreLocation.databaseURL()
        let connection = try SQLiteConnection(path: url.path(percentEncoded: false))
        try connection.execute("PRAGMA journal_mode = WAL")
        return try NoteStore(connection: connection, location: url)
    }

    static func inMemory() throws -> NoteStore {
        try NoteStore(connection: .inMemory())
    }

    func didWrite() {
        revision += 1
    }

    // MARK: Notes

    @discardableResult
    func createNote(text: String, source: NoteSource, at date: Date = .now) throws -> Note {
        let note = Note(id: UUID(), text: text, createdAt: date, updatedAt: date, source: source, embedding: nil, keywords: nil, deletedAt: nil)
        try db.run(
            "INSERT INTO note (id, text, created_at, updated_at, source) VALUES (?, ?, ?, ?, ?)",
            [note.id, note.text, note.createdAt, note.updatedAt, note.source.rawValue]
        )
        didWrite()
        return note
    }

    func note(id: UUID) throws -> Note? {
        try db.query("SELECT \(Self.noteColumns) FROM note WHERE id = ?", [id], Self.mapNote).first
    }

    /// Live notes, newest first.
    func notes() throws -> [Note] {
        try db.query("SELECT \(Self.noteColumns) FROM note WHERE deleted_at IS NULL ORDER BY created_at DESC", [], Self.mapNote)
    }

    /// Notes in Recently Deleted, most recently deleted first.
    func deletedNotes() throws -> [Note] {
        try db.query("SELECT \(Self.noteColumns) FROM note WHERE deleted_at IS NOT NULL ORDER BY deleted_at DESC", [], Self.mapNote)
    }

    func updateText(of id: UUID, to text: String, at date: Date = .now) throws {
        try db.run("UPDATE note SET text = ?, updated_at = ? WHERE id = ?", [text, date, id])
        didWrite()
    }

    func setEmbedding(_ vector: [Float], for id: UUID) throws {
        try db.run("UPDATE note SET embedding = ? WHERE id = ?", [EmbeddingCodec.encode(vector), id])
        didWrite()
    }

    func moveToRecentlyDeleted(_ id: UUID, at date: Date = .now) throws {
        try db.run("UPDATE note SET deleted_at = ? WHERE id = ? AND deleted_at IS NULL", [date, id])
        didWrite()
    }

    func restore(_ id: UUID) throws {
        try db.run("UPDATE note SET deleted_at = NULL WHERE id = ?", [id])
        didWrite()
    }

    /// Removes a note and everything that points at it. Used by Undo and by emptying Recently Deleted.
    func deletePermanently(_ id: UUID) throws {
        try db.run("DELETE FROM note WHERE id = ?", [id])
        didWrite()
    }

    @discardableResult
    func purgeRecentlyDeleted(olderThan cutoff: Date) throws -> Int {
        try db.run("DELETE FROM note WHERE deleted_at IS NOT NULL AND deleted_at < ?", [cutoff])
        let removed = db.changes
        if removed > 0 { didWrite() }
        return removed
    }

    // MARK: Mapping

    static let noteColumns = "id, text, created_at, updated_at, source, embedding, deleted_at, keywords"

    nonisolated static func mapNote(_ row: SQLRow) -> Note {
        Note(
            id: row.uuid(0) ?? UUID(),
            text: row.string(1),
            createdAt: row.date(2),
            updatedAt: row.date(3),
            source: NoteSource(rawValue: row.string(4)) ?? .typed,
            embedding: row.data(5).map(EmbeddingCodec.decode),
            keywords: row.isNull(7) ? nil : KeywordCodec.decode(row.string(7)),
            deletedAt: row.optionalDate(6)
        )
    }
}
