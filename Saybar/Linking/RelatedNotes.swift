import Foundation

/// Picks what the toast's "Related to …" line shows, and how a note is named there.
nonisolated enum RelatedNotes {
    static let titleLength = 40

    /// The strongest related note filed in a different category from the new note.
    /// Notes in Inbox never count as "a different category".
    static func crossCategory(
        newNoteCategory: UUID?,
        suggestions: [(noteID: UUID, score: Double)],
        categoryOf: (UUID) -> UUID?
    ) -> UUID? {
        suggestions
            .sorted { $0.score > $1.score }
            .first { suggestion in
                guard let other = categoryOf(suggestion.noteID) else { return false }
                return other != newNoteCategory
            }?
            .noteID
    }

    /// A short name for a note: its first line, cut at a word boundary.
    static func title(of text: String) -> String {
        let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        let trimmed = firstLine.trimmingCharacters(in: .whitespaces)
        guard trimmed.count > titleLength else { return trimmed }
        let cut = trimmed.prefix(titleLength)
        let wordBoundary = cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut
        return wordBoundary.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) + "…"
    }
}
