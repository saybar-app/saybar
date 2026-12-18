import Foundation
import NaturalLanguage

/// A note's words, as lowercase dictionary forms ("running" → "run"), without filler words that
/// say little about the topic.
nonisolated enum KeywordExtractor {
    /// Words for linking notes: nouns, names and adjectives. Verbs are left out; "work on",
    /// "book" and "fix" are shared by notes about entirely different things.
    static func linkKeywords(in text: String) -> Set<String> {
        words(in: text, classes: [.noun, .adjective, .otherWord])
    }

    /// Words that show a note is about something, verbs included. Used by the sorting gate.
    static func contentWords(in text: String) -> Set<String> {
        words(in: text, classes: [.noun, .verb, .adjective, .otherWord])
    }

    private static func words(in text: String, classes: Set<NLTag>) -> Set<String> {
        let tagger = NLTagger(tagSchemes: [.lexicalClass, .lemma])
        tagger.string = text
        var words = Set<String>()
        let options: NLTagger.Options = [.omitPunctuation, .omitWhitespace]
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass, options: options) { tag, range in
            guard let tag, classes.contains(tag) else { return true }
            let lemma = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma).0?.rawValue ?? String(text[range])
            let word = lemma.lowercased()
            if word.count >= minimumLength, !fillerWords.contains(word), word.contains(where: \.isLetter) {
                words.insert(word)
            }
            return true
        }
        return words
    }

    private static let minimumLength = 3

    /// Common words that appear in notes of every kind and would link unrelated notes.
    private static let fillerWords: Set<String> = [
        "ask", "be", "book", "bring", "buy", "call", "change", "check", "come", "do", "find", "get",
        "give", "go", "have", "keep", "know", "let", "like", "look", "make", "move", "need", "order",
        "pack", "pay", "pick", "put", "remember", "remind", "renew", "say", "see", "send", "show",
        "take", "tell", "think", "try", "use", "want", "write",
        "new", "old", "good", "next", "last", "more", "other", "same", "few", "many", "much",
        "thing", "way", "time", "today", "tomorrow", "tonight", "yesterday", "week", "day", "morning",
        "evening", "afternoon", "night", "monday", "tuesday", "wednesday", "thursday", "friday",
        "saturday", "sunday", "note", "maybe",
        // Generic planning words that turn up as nouns in notes about anything.
        "work", "plan", "setup", "stuff", "list", "idea", "task", "thought",
        // Modal and helper verbs carry no topic ("Well, this should be.").
        "should", "would", "could", "might", "must", "shall", "will", "can", "may", "ought",
    ]
}
