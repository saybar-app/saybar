import Foundation

extension NoteStore {

    func setFeatures(_ features: TextFeatures, for id: UUID) throws {
        try db.run(
            "UPDATE note SET embedding = ?, keywords = ? WHERE id = ?",
            [features.embedding.map(EmbeddingCodec.encode), KeywordCodec.encode(features.keywords.sorted()), id]
        )
        didWrite()
    }

    /// Live notes whose features have been worked out, with their primary category.
    func featureRecords() throws -> [NoteFeatureRecord] {
        try db.query(
            """
            SELECT n.id, n.text, n.embedding, n.keywords, nc.category_id
            FROM note n
            LEFT JOIN note_category nc ON nc.note_id = n.id AND nc.is_primary = 1
            WHERE n.deleted_at IS NULL AND n.keywords IS NOT NULL
            """,
            []
        ) { row in
            NoteFeatureRecord(
                noteID: row.uuid(0) ?? UUID(),
                text: row.string(1),
                features: TextFeatures(
                    embedding: row.data(2).map(EmbeddingCodec.decode),
                    keywords: Set(KeywordCodec.decode(row.string(3)))
                ),
                primaryCategoryID: row.uuid(4)
            )
        }
    }

    /// Live notes saved before features existed, oldest first.
    func notesMissingFeatures() throws -> [Note] {
        try db.query(
            "SELECT \(Self.noteColumns) FROM note WHERE keywords IS NULL AND deleted_at IS NULL ORDER BY created_at",
            [],
            Self.mapNote
        )
    }

    /// The user's most recent re-filings as sorting examples: each note once, with the category
    /// it was moved to. Moves to Inbox are left out.
    func correctionExamples(limit: Int = 10) throws -> [SortingExample] {
        let rows = try db.query(
            """
            SELECT co.note_id, n.text, c.name
            FROM correction co
            JOIN note n ON n.id = co.note_id
            JOIN category c ON c.id = co.to_category_id
            WHERE n.deleted_at IS NULL
            ORDER BY co.created_at DESC, co.id DESC
            """,
            []
        ) { ($0.string(0), SortingExample(noteID: $0.uuid(0) ?? UUID(), text: $0.string(1), category: $0.string(2))) }
        var seen = Set<String>()
        return Array(rows.filter { seen.insert($0.0).inserted }.map(\.1).prefix(limit))
    }

    /// How many suggested (not yet confirmed or dismissed) links each note has.
    func suggestedLinkCounts() throws -> [UUID: Int] {
        var counts: [UUID: Int] = [:]
        let pairs = try db.query("SELECT note_a_id, note_b_id FROM link WHERE status = 'suggested'", []) { ($0.uuid(0), $0.uuid(1)) }
        for (a, b) in pairs {
            if let a { counts[a, default: 0] += 1 }
            if let b { counts[b, default: 0] += 1 }
        }
        return counts
    }
}
