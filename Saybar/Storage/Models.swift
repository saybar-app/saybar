import Foundation

nonisolated enum NoteSource: String, Sendable, Codable {
    case voice
    case typed
}

/// Who made a decision. User decisions always win over the model.
nonisolated enum Origin: String, Sendable, Codable {
    case ai
    case user
}

nonisolated enum LinkStatus: String, Sendable, Codable {
    case suggested
    case confirmed
    case dismissed
}

nonisolated struct Note: Identifiable, Hashable, Sendable {
    let id: UUID
    var text: String
    let createdAt: Date
    var updatedAt: Date
    let source: NoteSource
    var embedding: [Float]?
    var keywords: [String]?
    var deletedAt: Date?

    var isDeleted: Bool { deletedAt != nil }
}

nonisolated struct Category: Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var colorIndex: Int
    let createdAt: Date
    let createdBy: Origin
}

nonisolated struct NoteCategory: Hashable, Sendable {
    let noteID: UUID
    let categoryID: UUID
    var isPrimary: Bool
    var origin: Origin
}

nonisolated struct Link: Hashable, Sendable {
    /// Always the lower of the two ids, so a pair has one row whichever way round it was made.
    let noteAID: UUID
    let noteBID: UUID
    var origin: Origin
    var score: Double?
    var status: LinkStatus

    static func orderedPair(_ first: UUID, _ second: UUID) -> (UUID, UUID) {
        first.uuidString < second.uuidString ? (first, second) : (second, first)
    }

    func other(than noteID: UUID) -> UUID {
        noteID == noteAID ? noteBID : noteAID
    }
}

nonisolated struct Correction: Hashable, Sendable {
    let id: Int64
    let noteID: UUID
    /// `nil` means Inbox.
    let fromCategoryID: UUID?
    /// `nil` means Inbox.
    let toCategoryID: UUID?
    let createdAt: Date
}

/// Keywords are stored as one space-separated string.
nonisolated enum KeywordCodec {
    static func encode(_ keywords: [String]) -> String {
        keywords.joined(separator: " ")
    }

    static func decode(_ text: String) -> [String] {
        text.split(separator: " ").map(String.init)
    }
}

/// Embeddings are stored as little-endian Float32 bytes.
nonisolated enum EmbeddingCodec {
    static func encode(_ vector: [Float]) -> Data {
        vector.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    static func decode(_ data: Data) -> [Float] {
        data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }
}
