import Foundation
import SQLite3

nonisolated struct SQLiteError: Error, CustomStringConvertible {
    let code: Int32
    let message: String
    var description: String { "SQLite error \(code): \(message)" }
}

nonisolated enum SQLValue: Sendable, Equatable {
    case null
    case integer(Int64)
    case real(Double)
    case text(String)
    case blob(Data)
}

nonisolated protocol SQLBindable {
    var sqlValue: SQLValue { get }
}

nonisolated extension SQLValue: SQLBindable { var sqlValue: SQLValue { self } }
nonisolated extension Int: SQLBindable { var sqlValue: SQLValue { .integer(Int64(self)) } }
nonisolated extension Int64: SQLBindable { var sqlValue: SQLValue { .integer(self) } }
nonisolated extension Double: SQLBindable { var sqlValue: SQLValue { .real(self) } }
nonisolated extension Bool: SQLBindable { var sqlValue: SQLValue { .integer(self ? 1 : 0) } }
nonisolated extension String: SQLBindable { var sqlValue: SQLValue { .text(self) } }
nonisolated extension Data: SQLBindable { var sqlValue: SQLValue { .blob(self) } }
nonisolated extension UUID: SQLBindable { var sqlValue: SQLValue { .text(uuidString) } }
nonisolated extension Date: SQLBindable { var sqlValue: SQLValue { .real(timeIntervalSince1970) } }
nonisolated extension Optional: SQLBindable where Wrapped: SQLBindable {
    var sqlValue: SQLValue { self?.sqlValue ?? .null }
}

/// One row of a query result. Only valid inside the mapping closure.
nonisolated struct SQLRow {
    fileprivate let statement: OpaquePointer

    func isNull(_ column: Int32) -> Bool { sqlite3_column_type(statement, column) == SQLITE_NULL }
    func int64(_ column: Int32) -> Int64 { sqlite3_column_int64(statement, column) }
    func int(_ column: Int32) -> Int { Int(int64(column)) }
    func bool(_ column: Int32) -> Bool { int64(column) != 0 }
    func double(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }

    func string(_ column: Int32) -> String {
        guard let text = sqlite3_column_text(statement, column) else { return "" }
        return String(cString: text)
    }

    func data(_ column: Int32) -> Data? {
        guard !isNull(column), let bytes = sqlite3_column_blob(statement, column) else { return nil }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
    }

    func uuid(_ column: Int32) -> UUID? { isNull(column) ? nil : UUID(uuidString: string(column)) }
    func date(_ column: Int32) -> Date { Date(timeIntervalSince1970: double(column)) }
    func optionalDate(_ column: Int32) -> Date? { isNull(column) ? nil : date(column) }
    func optionalDouble(_ column: Int32) -> Double? { isNull(column) ? nil : double(column) }
}

/// A minimal wrapper over the system SQLite library. One connection, used from one actor at a time.
nonisolated final class SQLiteConnection {
    private let handle: OpaquePointer
    private var transactionDepth = 0

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(path: String) throws {
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let rc = sqlite3_open_v2(path, &db, flags, nil)
        guard rc == SQLITE_OK, let db else {
            let message = db.map { String(cString: sqlite3_errmsg($0)) } ?? "Unable to open database"
            sqlite3_close_v2(db)
            throw SQLiteError(code: rc, message: message)
        }
        handle = db
        try execute("PRAGMA foreign_keys = ON")
    }

    static func inMemory() throws -> SQLiteConnection {
        try SQLiteConnection(path: ":memory:")
    }

    deinit {
        sqlite3_close_v2(handle)
    }

    /// Runs one or more statements with no bindings.
    func execute(_ sql: String) throws {
        var errorMessage: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(handle, sql, nil, nil, &errorMessage)
        guard rc == SQLITE_OK else {
            let message = errorMessage.map { String(cString: $0) } ?? lastErrorMessage
            sqlite3_free(errorMessage)
            throw SQLiteError(code: rc, message: message)
        }
    }

    func run(_ sql: String, _ bindings: [any SQLBindable] = []) throws {
        try withStatement(sql, bindings) { statement in
            let rc = sqlite3_step(statement)
            guard rc == SQLITE_DONE || rc == SQLITE_ROW else { throw error(rc) }
        }
    }

    func query<T>(_ sql: String, _ bindings: [any SQLBindable] = [], _ map: (SQLRow) throws -> T) throws -> [T] {
        try withStatement(sql, bindings) { statement in
            var rows: [T] = []
            while true {
                let rc = sqlite3_step(statement)
                if rc == SQLITE_ROW {
                    rows.append(try map(SQLRow(statement: statement)))
                } else if rc == SQLITE_DONE {
                    return rows
                } else {
                    throw error(rc)
                }
            }
        }
    }

    func scalarInt(_ sql: String, _ bindings: [any SQLBindable] = []) throws -> Int? {
        try query(sql, bindings) { $0.isNull(0) ? nil : $0.int(0) }.first ?? nil
    }

    /// Runs `body` atomically. Nested calls join the outer transaction through savepoints.
    func transaction<T>(_ body: () throws -> T) throws -> T {
        let name = "sp\(transactionDepth)"
        try execute("SAVEPOINT \(name)")
        transactionDepth += 1
        do {
            let result = try body()
            transactionDepth -= 1
            try execute("RELEASE \(name)")
            return result
        } catch {
            transactionDepth -= 1
            try? execute("ROLLBACK TO \(name)")
            try? execute("RELEASE \(name)")
            throw error
        }
    }

    var changes: Int { Int(sqlite3_changes(handle)) }

    func userVersion() throws -> Int {
        try scalarInt("PRAGMA user_version") ?? 0
    }

    func setUserVersion(_ version: Int) throws {
        try execute("PRAGMA user_version = \(version)")
    }

    // MARK: Private

    private var lastErrorMessage: String { String(cString: sqlite3_errmsg(handle)) }

    private func error(_ code: Int32) -> SQLiteError {
        SQLiteError(code: code, message: lastErrorMessage)
    }

    private func withStatement<T>(_ sql: String, _ bindings: [any SQLBindable], _ body: (OpaquePointer) throws -> T) throws -> T {
        var statement: OpaquePointer?
        let rc = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard rc == SQLITE_OK, let statement else { throw error(rc) }
        defer { sqlite3_finalize(statement) }
        for (offset, value) in bindings.enumerated() {
            try bind(value.sqlValue, at: Int32(offset + 1), in: statement)
        }
        return try body(statement)
    }

    private func bind(_ value: SQLValue, at index: Int32, in statement: OpaquePointer) throws {
        let rc: Int32
        switch value {
        case .null:
            rc = sqlite3_bind_null(statement, index)
        case .integer(let int):
            rc = sqlite3_bind_int64(statement, index, int)
        case .real(let double):
            rc = sqlite3_bind_double(statement, index, double)
        case .text(let string):
            rc = sqlite3_bind_text(statement, index, string, -1, Self.transient)
        case .blob(let data):
            rc = data.withUnsafeBytes { buffer in
                sqlite3_bind_blob(statement, index, buffer.baseAddress, Int32(buffer.count), Self.transient)
            }
        }
        guard rc == SQLITE_OK else { throw error(rc) }
    }
}
