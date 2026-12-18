import Foundation

/// The rules the app applies to the model's answer: prefer an existing category,
/// names are one or two words in Title Case, never more than one new category per note.
nonisolated enum SortingRules {
    static let maximumWords = 2
    static let maximumSecondary = 2

    /// Names that are not real categories. A note given one of these stays in Inbox.
    static let blockedNames: Set<String> = [
        "inbox", "note", "notes", "misc", "miscellaneous", "other", "others", "general",
        "uncategorized", "uncategorised", "reminder", "reminders", "to do", "todo", "to-do",
        "task", "tasks", "stuff", "random", "none", "unknown",
    ]

    enum Primary: Equatable {
        case existing(String)
        case new(String)
        case inbox

        var name: String? {
            switch self {
            case .existing(let name), .new(let name): name
            case .inbox: nil
            }
        }
    }

    struct Decision: Equatable {
        var primary: Primary
        /// Existing categories only, so a note never creates more than one new category.
        var secondary: [String]
    }

    /// - Parameters:
    ///   - fit: how sure the model is. `.none` leaves the note in Inbox. `.weak` files it only into
    ///     an existing category whose notes score at least `weakFloor` against it, and never creates
    ///     one. `.clear` follows the model.
    ///   - scores: each existing category's similarity to the note, by name.
    ///   - evidence: categories holding a note that shares a distinctive word with this one.
    ///   - reuseFloor: a new name gives way to the best-matching existing category when that
    ///     category's notes score at least this and share a distinctive word, so "Travel" isn't
    ///     created next to "trip". The same match also wins over an existing choice whose notes
    ///     score below `weakFloor`.
    static func decide(
        fit: SortingFit = .clear,
        category: String,
        alsoIn: [String],
        existing: [String],
        allowNew: Bool,
        scores: [String: Double] = [:],
        evidence: Set<String> = [],
        weakFloor: Double = 0,
        reuseFloor: Double = .infinity
    ) -> Decision {
        let best = scores.filter { existing.contains($0.key) && evidence.contains($0.key) }.max { $0.value < $1.value }
        let primary: Primary
        if fit == .none {
            primary = .inbox
        } else if let name = normalizedName(category) {
            if let match = match(name, in: existing) {
                let matchScore = scores[match] ?? 0
                if let best, best.key != match, best.value >= reuseFloor, matchScore < weakFloor {
                    primary = .existing(best.key)
                } else {
                    primary = fit == .weak && matchScore < weakFloor ? .inbox : .existing(match)
                }
            } else if let best, best.value >= reuseFloor, fit == .clear || best.value >= weakFloor {
                primary = .existing(best.key)
            } else {
                primary = allowNew && fit == .clear ? .new(name) : .inbox
            }
        } else {
            primary = .inbox
        }
        guard let primaryName = primary.name else { return Decision(primary: .inbox, secondary: []) }

        var secondary: [String] = []
        for raw in alsoIn {
            guard let name = normalizedName(raw), let match = match(name, in: existing),
                  match != primaryName, !secondary.contains(match) else { continue }
            secondary.append(match)
            if secondary.count == maximumSecondary { break }
        }
        return Decision(primary: primary, secondary: secondary)
    }

    /// Keeps only secondary categories the note is measurably close to. The model adds them
    /// too freely; the notes already filed there have to agree.
    static func confirmSecondaries(_ names: [String], scores: [String: Double], threshold: Double) -> [String] {
        names.filter { (scores[$0] ?? 0) >= threshold }
    }

    /// Cleans a proposed name: letters, digits, spaces, "&", "'" and "-" only; at most two words
    /// ("&" between them doesn't count); Title Case, keeping short acronyms such as "DIY".
    /// Returns nil for empty or blocked names.
    static func normalizedName(_ raw: String) -> String? {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " &'-"))
        let cleaned = String(raw.unicodeScalars.filter { allowed.contains($0) })
        var words: [String] = []
        var wordCount = 0
        for token in cleaned.split(whereSeparator: \.isWhitespace) {
            if token == "&" {
                if !words.isEmpty { words.append("&") }
                continue
            }
            guard wordCount < maximumWords else { break }
            words.append(titleCased(token))
            wordCount += 1
        }
        while words.last == "&" { words.removeLast() }
        guard !words.isEmpty else { return nil }
        let name = words.joined(separator: " ")
        guard name.contains(where: \.isLetter), !blockedNames.contains(name.lowercased()) else { return nil }
        return name
    }

    /// An existing category with the same name, ignoring case and a plural "s" ("Idea" finds "Ideas").
    static func match(_ name: String, in existing: [String]) -> String? {
        let key = matchKey(name)
        return existing.first { matchKey($0) == key }
    }

    private static func titleCased(_ word: Substring) -> String {
        let isAcronym = word.count <= 4 && word == word.uppercased() && word.contains(where: \.isLetter)
        if isAcronym { return String(word) }
        return word.prefix(1).uppercased() + word.dropFirst().lowercased()
    }

    private static func matchKey(_ name: String) -> String {
        name.lowercased()
            .split(separator: " ")
            .map { word in
                word.count > 3 && word.hasSuffix("s") && !word.hasSuffix("ss") ? String(word.dropLast()) : String(word)
            }
            .joined(separator: " ")
    }
}
