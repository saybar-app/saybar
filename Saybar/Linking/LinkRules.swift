import Foundation

/// Which notes to suggest as related to a new one.
nonisolated enum LinkRules {
    /// Tuned on 10 December 2026 against a set of short, messy voice notes and a set of twenty varied notes: every score from
    /// 0.10 to 0.24 gave the same links once evidence is required; 0.20 sits in the middle.
    /// Tunable with `defaults write <bundle id> linkThreshold <value>`.
    static let defaultThreshold = 0.20
    static let maximumSuggestions = 5

    struct Candidate: Equatable, Sendable {
        let noteID: UUID
        let score: Double
        /// A shared distinctive word, or very close meaning (see `Similarity.hasEvidence`).
        let hasEvidence: Bool
    }

    /// Candidates with evidence and above the threshold, strongest first, at most `limit`. A
    /// candidate that already has five suggested links is skipped, so no note collects more.
    static func suggestions(
        from candidates: [Candidate],
        threshold: Double,
        existingSuggestionCounts: [UUID: Int] = [:],
        limit: Int = maximumSuggestions
    ) -> [Candidate] {
        Array(
            candidates
                .filter { $0.hasEvidence && $0.score >= threshold }
                .filter { (existingSuggestionCounts[$0.noteID] ?? 0) < maximumSuggestions }
                .sorted { $0.score > $1.score }
                .prefix(max(0, min(limit, maximumSuggestions)))
        )
    }
}
