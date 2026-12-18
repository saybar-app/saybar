import Foundation

/// Versioned schema. Each step runs once, in order, inside a transaction; `PRAGMA user_version`
/// records the last step applied. Never edit a shipped step: add a new one.
nonisolated enum Migrations {
    struct Step {
        let version: Int
        let sql: String
    }

    struct NewerSchemaError: Error, CustomStringConvertible {
        let found: Int
        let supported: Int
        var description: String { "Database schema \(found) is newer than this build supports (\(supported))." }
    }

    static let steps: [Step] = [
        Step(version: 1, sql: v1),
        Step(version: 2, sql: v2),
        Step(version: 3, sql: v3),
    ]

    static var latestVersion: Int { steps.last?.version ?? 0 }

    static func migrate(_ db: SQLiteConnection) throws {
        let current = try db.userVersion()
        guard current <= latestVersion else {
            throw NewerSchemaError(found: current, supported: latestVersion)
        }
        for step in steps where step.version > current {
            try db.transaction {
                try db.execute(step.sql)
                try db.setUserVersion(step.version)
            }
        }
    }

    // MARK: Steps

    /// Keywords became nouns, names and adjectives only, and links need real evidence.
    /// Clears every suggestion the app made, and every note's keywords, so both are rebuilt at
    /// launch. Links the user confirmed, made or removed are kept.
    private static let v3 = """
    DELETE FROM link WHERE status = 'suggested' AND origin = 'ai';
    UPDATE note SET keywords = NULL;
    """

    /// The note's distinctive words (lowercase lemmas, space-separated) for linking.
    /// NULL means not worked out yet.
    private static let v2 = """
    ALTER TABLE note ADD COLUMN keywords TEXT;
    """

    /// Dates are seconds since 1970; ids are UUID strings.
    /// Inbox is not a row: a note with no primary category is in Inbox.
    private static let v1 = """
    CREATE TABLE note (
        id          TEXT PRIMARY KEY NOT NULL,
        text        TEXT NOT NULL,
        created_at  REAL NOT NULL,
        updated_at  REAL NOT NULL,
        source      TEXT NOT NULL CHECK (source IN ('voice', 'typed')),
        embedding   BLOB,
        deleted_at  REAL
    );
    CREATE INDEX note_created_at ON note(created_at);
    CREATE INDEX note_deleted_at ON note(deleted_at);

    CREATE TABLE category (
        id           TEXT PRIMARY KEY NOT NULL,
        name         TEXT NOT NULL,
        color_index  INTEGER NOT NULL,
        created_at   REAL NOT NULL,
        created_by   TEXT NOT NULL CHECK (created_by IN ('ai', 'user'))
    );
    CREATE UNIQUE INDEX category_name ON category(name COLLATE NOCASE);

    CREATE TABLE note_category (
        note_id      TEXT NOT NULL REFERENCES note(id) ON DELETE CASCADE,
        category_id  TEXT NOT NULL REFERENCES category(id) ON DELETE CASCADE,
        is_primary   INTEGER NOT NULL DEFAULT 0,
        origin       TEXT NOT NULL CHECK (origin IN ('ai', 'user')),
        PRIMARY KEY (note_id, category_id)
    );
    CREATE UNIQUE INDEX note_category_one_primary ON note_category(note_id) WHERE is_primary = 1;
    CREATE INDEX note_category_category ON note_category(category_id);

    CREATE TABLE link (
        note_a_id   TEXT NOT NULL REFERENCES note(id) ON DELETE CASCADE,
        note_b_id   TEXT NOT NULL REFERENCES note(id) ON DELETE CASCADE,
        origin      TEXT NOT NULL CHECK (origin IN ('ai', 'user')),
        score       REAL,
        status      TEXT NOT NULL CHECK (status IN ('suggested', 'confirmed', 'dismissed')),
        created_at  REAL NOT NULL,
        PRIMARY KEY (note_a_id, note_b_id),
        CHECK (note_a_id < note_b_id)
    );
    CREATE INDEX link_note_b ON link(note_b_id);

    CREATE TABLE correction (
        id                INTEGER PRIMARY KEY AUTOINCREMENT,
        note_id           TEXT NOT NULL REFERENCES note(id) ON DELETE CASCADE,
        from_category_id  TEXT REFERENCES category(id) ON DELETE SET NULL,
        to_category_id    TEXT REFERENCES category(id) ON DELETE SET NULL,
        created_at        REAL NOT NULL
    );
    CREATE INDEX correction_note ON correction(note_id);
    CREATE INDEX correction_created_at ON correction(created_at);
    """
}
