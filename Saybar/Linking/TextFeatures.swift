import Foundation

/// What the app knows about a note's text for comparing notes: a sentence embedding (its
/// meaning, as Apple's model sees it) and its distinctive words.
nonisolated struct TextFeatures: Equatable, Sendable {
    var embedding: [Float]?
    var keywords: Set<String>

    static let empty = TextFeatures(embedding: nil, keywords: [])
}

/// A stored note's features plus where it is filed, for linking and similarity sorting.
nonisolated struct NoteFeatureRecord: Equatable, Sendable {
    let noteID: UUID
    let text: String
    let features: TextFeatures
    /// `nil` means Inbox.
    let primaryCategoryID: UUID?
}
