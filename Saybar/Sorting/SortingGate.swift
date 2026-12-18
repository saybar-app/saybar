import Foundation

/// Decides whether a note is worth sorting at all. Fragments such as "anyway" or
/// "Well, this should be." stay in Inbox and never reach the model.
nonisolated enum SortingGate {
    static let minimumWords = 3

    static func allowsSorting(_ text: String) -> Bool {
        wordCount(text) >= minimumWords && !KeywordExtractor.contentWords(in: text).isEmpty
    }

    /// Words that contain at least one letter or digit.
    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).filter { $0.contains { $0.isLetter || $0.isNumber } }.count
    }
}

/// How well the model thinks a note fits a category.
nonisolated enum SortingFit: String, Sendable {
    /// The note is clearly about one area.
    case clear
    /// The model can only guess.
    case weak
    /// A fragment, an unfinished sentence, or a remark about nothing in particular.
    case none

    /// Reads the model's answer. Anything unexpected counts as a guess.
    init(modelAnswer: String) {
        self = SortingFit(rawValue: modelAnswer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) ?? .weak
    }
}
