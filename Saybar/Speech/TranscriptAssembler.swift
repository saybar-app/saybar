import Foundation

/// Builds the transcript from the recogniser's results. Final results are appended in order;
/// a volatile result is the recogniser's current guess for the words after them and replaces
/// the previous guess. The text is kept exactly as recognised.
nonisolated struct TranscriptAssembler: Equatable, Sendable {
    private(set) var finalized = ""
    private(set) var volatile = ""

    mutating func apply(_ text: String, isFinal: Bool) {
        if isFinal {
            finalized = Self.join(finalized, text)
            volatile = ""
        } else {
            volatile = text
        }
    }

    /// Everything heard so far, for the capture pill.
    var display: String {
        Self.join(finalized, volatile).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The text to save: everything heard. Normally every word is final by now; if finalising
    /// failed or timed out, the last guess is kept rather than dropped.
    var textToSave: String {
        display
    }

    /// Words that were heard but never confirmed as final.
    var hasUnfinalisedTail: Bool {
        !volatile.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isEmpty: Bool { display.isEmpty }

    /// Joins two segments with a single space unless one is already there or the second starts
    /// with punctuation.
    static func join(_ first: String, _ second: String) -> String {
        guard let last = first.last else { return second }
        guard let next = second.first else { return first }
        if last.isWhitespace || next.isWhitespace || next.isPunctuation {
            return first + second
        }
        return first + " " + second
    }
}
