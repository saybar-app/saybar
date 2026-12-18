import Foundation

nonisolated struct SelfLinkError: Error {}

extension NoteStore {

    /// Records a suggested link from the linker. A pair that already has a link keeps it:
    /// a dismissed pair is never suggested again, and a confirmed or user link is never downgraded.
    /// - Returns: whether a new suggestion was stored or an existing suggestion's score updated.
    @discardableResult
    func suggestLink(between first: UUID, and second: UUID, score: Double, at date: Date = .now) throws -> Bool {
        guard first != second else { throw SelfLinkError() }
        let (a, b) = Link.orderedPair(first, second)
        try db.run(
            """
            INSERT INTO link (note_a_id, note_b_id, origin, score, status, created_at) VALUES (?, ?, 'ai', ?, 'suggested', ?)
            ON CONFLICT (note_a_id, note_b_id) DO UPDATE SET score = excluded.score
            WHERE link.status = 'suggested' AND link.origin = 'ai'
            """,
            [a, b, score, date]
        )
        let applied = db.changes > 0
        if applied { didWrite() }
        return applied
    }

    /// The user links two notes by hand. This overrides an earlier dismissal.
    func linkByUser(_ first: UUID, _ second: UUID, at date: Date = .now) throws {
        guard first != second else { throw SelfLinkError() }
        let (a, b) = Link.orderedPair(first, second)
        try db.run(
            """
            INSERT INTO link (note_a_id, note_b_id, origin, score, status, created_at) VALUES (?, ?, 'user', NULL, 'confirmed', ?)
            ON CONFLICT (note_a_id, note_b_id) DO UPDATE SET origin = 'user', status = 'confirmed'
            """,
            [a, b, date]
        )
        didWrite()
    }

    /// The user confirms a suggestion.
    func confirmLink(_ first: UUID, _ second: UUID) throws {
        let (a, b) = Link.orderedPair(first, second)
        try db.run("UPDATE link SET status = 'confirmed', origin = 'user' WHERE note_a_id = ? AND note_b_id = ?", [a, b])
        didWrite()
    }

    /// The user removes a link. The pair is remembered as dismissed so it is never suggested again.
    func removeLink(_ first: UUID, _ second: UUID) throws {
        let (a, b) = Link.orderedPair(first, second)
        try db.run("UPDATE link SET status = 'dismissed', origin = 'user' WHERE note_a_id = ? AND note_b_id = ?", [a, b])
        didWrite()
    }

    func link(between first: UUID, and second: UUID) throws -> Link? {
        let (a, b) = Link.orderedPair(first, second)
        return try db.query("SELECT \(Self.linkColumns) FROM link WHERE note_a_id = ? AND note_b_id = ?", [a, b], Self.mapLink).first
    }

    /// Links touching a note, strongest first. Dismissed links are left out unless asked for.
    func links(for noteID: UUID, includeDismissed: Bool = false) throws -> [Link] {
        let statusFilter = includeDismissed ? "" : "AND status != 'dismissed'"
        return try db.query(
            "SELECT \(Self.linkColumns) FROM link WHERE (note_a_id = ? OR note_b_id = ?) \(statusFilter) ORDER BY score DESC",
            [noteID, noteID],
            Self.mapLink
        )
    }

    // MARK: Mapping

    private static let linkColumns = "note_a_id, note_b_id, origin, score, status"

    private nonisolated static func mapLink(_ row: SQLRow) -> Link {
        Link(
            noteAID: row.uuid(0) ?? UUID(),
            noteBID: row.uuid(1) ?? UUID(),
            origin: Origin(rawValue: row.string(2)) ?? .ai,
            score: row.optionalDouble(3),
            status: LinkStatus(rawValue: row.string(4)) ?? .suggested
        )
    }
}
