import Foundation
import os

/// Suggests links between a new note and the notes already stored.
final class Linker {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "Linker")

    struct Suggestion: Equatable {
        let noteID: UUID
        let score: Double
        let sharedKeywords: [String]
    }

    private let store: NoteStore
    private let threshold: () -> Double

    init(store: NoteStore, threshold: @escaping () -> Double) {
        self.store = store
        self.threshold = threshold
    }

    /// Scores the note against every other stored note and records new suggestions, so that the
    /// note has at most five in all. Pairs already linked in any way are left as they are, and a
    /// pair the user removed stays removed.
    @discardableResult
    func link(_ noteID: UUID, features: TextFeatures, corpus: [NoteFeatureRecord]) -> [Suggestion] {
        let alreadyLinked = Set(((try? store.links(for: noteID, includeDismissed: true)) ?? []).map { $0.other(than: noteID) })
        let all = corpus.filter { $0.noteID != noteID }
        let others = all.filter { !alreadyLinked.contains($0.noteID) }
        guard !others.isEmpty else { return [] }
        let similarity = Similarity(corpus: all.map(\.features) + [features])
        let candidates = others.map {
            LinkRules.Candidate(noteID: $0.noteID, score: similarity.score(features, $0.features), hasEvidence: similarity.hasEvidence(features, $0.features))
        }

        let counts = (try? store.suggestedLinkCounts()) ?? [:]
        let remaining = LinkRules.maximumSuggestions - (counts[noteID] ?? 0)
        let chosen = LinkRules.suggestions(from: candidates, threshold: threshold(), existingSuggestionCounts: counts, limit: remaining)
        let keywordsByNote = Dictionary(uniqueKeysWithValues: others.map { ($0.noteID, $0.features.keywords) })

        var made: [Suggestion] = []
        for candidate in chosen {
            do {
                try store.suggestLink(between: noteID, and: candidate.noteID, score: candidate.score)
                // Only report pairs that are actually linked (not ones the user dismissed before).
                guard try store.link(between: noteID, and: candidate.noteID)?.status != .dismissed else { continue }
                let shared = similarity.sharedKeywords(features.keywords, keywordsByNote[candidate.noteID] ?? [])
                made.append(Suggestion(noteID: candidate.noteID, score: candidate.score, sharedKeywords: shared))
            } catch {
                Self.log.error("Could not store link: \(String(describing: error))")
            }
        }
        return made
    }
}
