import Foundation

nonisolated struct EmptyCategoryNameError: Error {}

extension NoteStore {

    // MARK: Categories

    func categories() throws -> [Category] {
        try db.query("SELECT \(Self.categoryColumns) FROM category ORDER BY name COLLATE NOCASE", [], Self.mapCategory)
    }

    func category(id: UUID) throws -> Category? {
        try db.query("SELECT \(Self.categoryColumns) FROM category WHERE id = ?", [id], Self.mapCategory).first
    }

    func category(named name: String) throws -> Category? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return try db.query("SELECT \(Self.categoryColumns) FROM category WHERE name = ? COLLATE NOCASE", [trimmed], Self.mapCategory).first
    }

    /// Creates a category, or returns the existing one with the same name (ignoring case).
    @discardableResult
    func createCategory(named name: String, createdBy: Origin, at date: Date = .now) throws -> Category {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw EmptyCategoryNameError() }
        if let existing = try category(named: trimmed) { return existing }
        let category = Category(id: UUID(), name: trimmed, colorIndex: try nextColorIndex(), createdAt: date, createdBy: createdBy)
        try db.run(
            "INSERT INTO category (id, name, color_index, created_at, created_by) VALUES (?, ?, ?, ?, ?)",
            [category.id, category.name, category.colorIndex, category.createdAt, category.createdBy.rawValue]
        )
        didWrite()
        return category
    }

    /// Colours are assigned in order and reused: the least-used slot wins, lowest slot on a tie.
    func nextColorIndex() throws -> Int {
        var counts = [Int](repeating: 0, count: Tokens.Palette.categoryCount)
        let used = try db.query("SELECT color_index, COUNT(*) FROM category GROUP BY color_index", []) { ($0.int(0), $0.int(1)) }
        for (slot, count) in used where counts.indices.contains(slot) {
            counts[slot] = count
        }
        let fewest = counts.min() ?? 0
        return counts.firstIndex(of: fewest) ?? 0
    }

    // MARK: Filing

    func assignments(for noteID: UUID) throws -> [NoteCategory] {
        try db.query(
            "SELECT note_id, category_id, is_primary, origin FROM note_category WHERE note_id = ? ORDER BY is_primary DESC",
            [noteID]
        ) { row in
            NoteCategory(
                noteID: row.uuid(0) ?? noteID,
                categoryID: row.uuid(1) ?? UUID(),
                isPrimary: row.bool(2),
                origin: Origin(rawValue: row.string(3)) ?? .ai
            )
        }
    }

    /// `nil` means the note is in Inbox.
    func primaryCategory(of noteID: UUID) throws -> Category? {
        try db.query(
            """
            SELECT c.id, c.name, c.color_index, c.created_at, c.created_by
            FROM note_category nc JOIN category c ON c.id = nc.category_id
            WHERE nc.note_id = ? AND nc.is_primary = 1
            """,
            [noteID],
            Self.mapCategory
        ).first
    }

    /// True once the user has filed this note by hand. The model must then leave it alone.
    func hasUserDecision(for noteID: UUID) throws -> Bool {
        let userAssignments = try db.scalarInt("SELECT COUNT(*) FROM note_category WHERE note_id = ? AND origin = 'user'", [noteID]) ?? 0
        let corrections = try db.scalarInt("SELECT COUNT(*) FROM correction WHERE note_id = ?", [noteID]) ?? 0
        return userAssignments + corrections > 0
    }

    /// Files a note from the sorter's result. Does nothing if the user has already decided.
    /// - Returns: whether the result was applied.
    @discardableResult
    func applySorting(noteID: UUID, primary: UUID, secondary: [UUID]) throws -> Bool {
        guard try !hasUserDecision(for: noteID) else { return false }
        var seen: Set<UUID> = [primary]
        let extras = secondary.filter { seen.insert($0).inserted }.prefix(2)
        try db.transaction {
            try db.run("DELETE FROM note_category WHERE note_id = ? AND origin = 'ai'", [noteID])
            try db.run(
                "INSERT INTO note_category (note_id, category_id, is_primary, origin) VALUES (?, ?, 1, 'ai')",
                [noteID, primary]
            )
            for categoryID in extras {
                try db.run(
                    "INSERT OR IGNORE INTO note_category (note_id, category_id, is_primary, origin) VALUES (?, ?, 0, 'ai')",
                    [noteID, categoryID]
                )
            }
        }
        didWrite()
        return true
    }

    /// The user moves a note to another category, or to Inbox when `categoryID` is nil.
    /// Recorded as a correction so the sorter can learn from it.
    func refile(noteID: UUID, to categoryID: UUID?, at date: Date = .now) throws {
        let from = try primaryCategory(of: noteID)?.id
        guard from != categoryID else { return }
        try db.transaction {
            try db.run("DELETE FROM note_category WHERE note_id = ? AND is_primary = 1", [noteID])
            if let categoryID {
                try db.run(
                    """
                    INSERT INTO note_category (note_id, category_id, is_primary, origin) VALUES (?, ?, 1, 'user')
                    ON CONFLICT (note_id, category_id) DO UPDATE SET is_primary = 1, origin = 'user'
                    """,
                    [noteID, categoryID]
                )
            }
            try db.run(
                "INSERT INTO correction (note_id, from_category_id, to_category_id, created_at) VALUES (?, ?, ?, ?)",
                [noteID, from, categoryID, date]
            )
        }
        didWrite()
    }

    /// Live notes the AI filed that the user has never filed, re-filed or added a category to.
    func aiFiledNotesWithoutUserDecision() throws -> [Note] {
        try db.query(
            """
            SELECT \(Self.noteColumns) FROM note n
            WHERE n.deleted_at IS NULL
              AND EXISTS (SELECT 1 FROM note_category WHERE note_id = n.id AND is_primary = 1)
              AND NOT EXISTS (SELECT 1 FROM note_category WHERE note_id = n.id AND origin = 'user')
              AND NOT EXISTS (SELECT 1 FROM correction WHERE note_id = n.id)
            ORDER BY n.created_at
            """,
            [],
            Self.mapNote
        )
    }

    /// Takes away the AI's filing so the note is back in Inbox. Never touches a user decision.
    /// - Returns: whether anything changed.
    @discardableResult
    func clearAISorting(_ noteID: UUID) throws -> Bool {
        guard try !hasUserDecision(for: noteID) else { return false }
        try db.run("DELETE FROM note_category WHERE note_id = ? AND origin = 'ai'", [noteID])
        let changed = db.changes > 0
        if changed { didWrite() }
        return changed
    }

    func recentCorrections(limit: Int = 10) throws -> [Correction] {
        try db.query(
            "SELECT id, note_id, from_category_id, to_category_id, created_at FROM correction ORDER BY created_at DESC, id DESC LIMIT ?",
            [limit]
        ) { row in
            Correction(id: row.int64(0), noteID: row.uuid(1) ?? UUID(), fromCategoryID: row.uuid(2), toCategoryID: row.uuid(3), createdAt: row.date(4))
        }
    }

    // MARK: Mapping

    private static let categoryColumns = "id, name, color_index, created_at, created_by"

    private nonisolated static func mapCategory(_ row: SQLRow) -> Category {
        Category(
            id: row.uuid(0) ?? UUID(),
            name: row.string(1),
            colorIndex: row.int(2),
            createdAt: row.date(3),
            createdBy: Origin(rawValue: row.string(4)) ?? .user
        )
    }
}
