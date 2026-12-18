import Foundation

/// Thrown when a rename would clash with another category's name (ignoring case).
nonisolated struct CategoryNameTakenError: Error {
    let existing: Category
}

extension NoteStore {

    // MARK: Categories

    func renameCategory(_ id: UUID, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw EmptyCategoryNameError() }
        if let existing = try category(named: trimmed), existing.id != id {
            throw CategoryNameTakenError(existing: existing)
        }
        try db.run("UPDATE category SET name = ? WHERE id = ?", [trimmed, id])
        didWrite()
    }

    func setColor(_ colorIndex: Int, forCategory id: UUID) throws {
        try db.run("UPDATE category SET color_index = ? WHERE id = ?", [colorIndex, id])
        didWrite()
    }

    /// Moves every note and every correction from `source` to `target`, then removes `source`.
    /// A note filed under both keeps one assignment; if `source` was its primary, `target` becomes it.
    func mergeCategory(_ source: UUID, into target: UUID) throws {
        guard source != target else { return }
        try db.transaction {
            let moving = try db.query(
                "SELECT note_id, is_primary FROM note_category WHERE category_id = ?",
                [source]
            ) { (noteID: $0.uuid(0), isPrimary: $0.bool(1)) }
            for row in moving {
                guard let noteID = row.noteID else { continue }
                let hasTarget = (try db.scalarInt("SELECT COUNT(*) FROM note_category WHERE note_id = ? AND category_id = ?", [noteID, target]) ?? 0) > 0
                if hasTarget {
                    try db.run("DELETE FROM note_category WHERE note_id = ? AND category_id = ?", [noteID, source])
                    if row.isPrimary {
                        try db.run("UPDATE note_category SET is_primary = 1 WHERE note_id = ? AND category_id = ?", [noteID, target])
                    }
                } else {
                    try db.run("UPDATE note_category SET category_id = ? WHERE note_id = ? AND category_id = ?", [target, noteID, source])
                }
            }
            try db.run("UPDATE correction SET from_category_id = ? WHERE from_category_id = ?", [target, source])
            try db.run("UPDATE correction SET to_category_id = ? WHERE to_category_id = ?", [target, source])
            try db.run("DELETE FROM category WHERE id = ?", [source])
        }
        didWrite()
    }

    /// Removes a category. Notes filed under it go to Inbox; its history stays, pointing at Inbox.
    func deleteCategory(_ id: UUID) throws {
        try db.run("DELETE FROM category WHERE id = ?", [id])
        didWrite()
    }

    // MARK: A note's categories

    /// The user adds a category to a note. A note in Inbox is filed there (a correction);
    /// otherwise the category is added alongside the primary.
    func addCategory(_ categoryID: UUID, toNote noteID: UUID, at date: Date = .now) throws {
        guard try primaryCategory(of: noteID) != nil else {
            try refile(noteID: noteID, to: categoryID, at: date)
            return
        }
        try db.run(
            """
            INSERT INTO note_category (note_id, category_id, is_primary, origin) VALUES (?, ?, 0, 'user')
            ON CONFLICT (note_id, category_id) DO UPDATE SET origin = 'user'
            """,
            [noteID, categoryID]
        )
        didWrite()
    }

    /// The user removes a category from a note. Removing the primary promotes the next category,
    /// or sends the note to Inbox, and is recorded as a correction.
    func removeCategory(_ categoryID: UUID, fromNote noteID: UUID, at date: Date = .now) throws {
        let current = try assignments(for: noteID)
        guard let removed = current.first(where: { $0.categoryID == categoryID }) else { return }
        guard removed.isPrimary else {
            try db.run("DELETE FROM note_category WHERE note_id = ? AND category_id = ?", [noteID, categoryID])
            didWrite()
            return
        }
        let next = current.first { !$0.isPrimary }?.categoryID
        try db.transaction {
            try db.run("DELETE FROM note_category WHERE note_id = ? AND category_id = ?", [noteID, categoryID])
            if let next {
                try db.run("UPDATE note_category SET is_primary = 1, origin = 'user' WHERE note_id = ? AND category_id = ?", [noteID, next])
            }
            try db.run(
                "INSERT INTO correction (note_id, from_category_id, to_category_id, created_at) VALUES (?, ?, ?, ?)",
                [noteID, categoryID, next, date]
            )
        }
        didWrite()
    }

    // MARK: Bulk reads for the Notes window

    func allAssignments() throws -> [NoteCategory] {
        try db.query("SELECT note_id, category_id, is_primary, origin FROM note_category", []) { row in
            NoteCategory(
                noteID: row.uuid(0) ?? UUID(),
                categoryID: row.uuid(1) ?? UUID(),
                isPrimary: row.bool(2),
                origin: Origin(rawValue: row.string(3)) ?? .ai
            )
        }
    }

    /// Links that are suggested or confirmed. Dismissed ones are remembered but not shown.
    func activeLinks() throws -> [Link] {
        try db.query(
            "SELECT note_a_id, note_b_id, origin, score, status FROM link WHERE status != 'dismissed'",
            []
        ) { row in
            Link(
                noteAID: row.uuid(0) ?? UUID(),
                noteBID: row.uuid(1) ?? UUID(),
                origin: Origin(rawValue: row.string(2)) ?? .ai,
                score: row.optionalDouble(3),
                status: LinkStatus(rawValue: row.string(4)) ?? .suggested
            )
        }
    }

    /// Settings › Data › Erase Everything: every note (Recently Deleted too), category, link and
    /// correction. The schema stays, so the app carries on with an empty store.
    func eraseEverything() throws {
        try db.transaction {
            for table in ["link", "note_category", "correction", "note", "category"] {
                try db.run("DELETE FROM \(table)", [])
            }
        }
        didWrite()
    }
}
