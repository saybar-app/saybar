import Foundation

/// Sorting without Apple Intelligence: file the note in the category whose notes it
/// is closest to, or leave it in Inbox when nothing is close. Also used to check the model's
/// secondary categories.
nonisolated enum SimilaritySorter {
    /// Tunable with `defaults write <bundle id> similaritySortThreshold <value>`.
    static let defaultThreshold = 0.30
    /// A category's score is the mean of the note's closest few similarities to its notes.
    static let neighbours = 3

    static func categoryScores(for features: TextFeatures, corpus: [NoteFeatureRecord], similarity: Similarity) -> [UUID: Double] {
        var byCategory: [UUID: [Double]] = [:]
        for record in corpus {
            guard let category = record.primaryCategoryID else { continue }
            byCategory[category, default: []].append(similarity.score(features, record.features))
        }
        return byCategory.mapValues { scores in
            let closest = scores.sorted(by: >).prefix(neighbours)
            return closest.reduce(0, +) / Double(closest.count)
        }
    }

    /// Categories holding at least one note that shares a distinctive word with this one.
    static func categoriesWithEvidence(for features: TextFeatures, corpus: [NoteFeatureRecord], similarity: Similarity) -> Set<UUID> {
        Set(corpus.compactMap { record in
            guard let category = record.primaryCategoryID,
                  !similarity.sharedKeywords(features.keywords, record.features.keywords).isEmpty else { return nil }
            return category
        })
    }

    static func bestCategory(scores: [UUID: Double], threshold: Double) -> UUID? {
        guard let best = scores.max(by: { $0.value < $1.value }), best.value >= threshold else { return nil }
        return best.key
    }
}
