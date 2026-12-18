import Foundation

/// How alike two notes are: half meaning (cosine of sentence embeddings), half shared
/// distinctive words (TF-IDF cosine). Words found in most notes weigh nothing, so "work" in
/// "Work on the …" never makes two notes related.
nonisolated struct Similarity: Sendable {
    static let meaningWeight = 0.5
    static let wordsWeight = 0.5
    /// Once there are this many notes, a word in more than `commonShare` of them is ignored.
    static let commonMinimumNotes = 10
    static let commonShare = 0.3
    /// Centring needs enough notes for the average to mean something.
    static let centringMinimumNotes = 10
    /// Meaning alone is evidence enough only when it is this close.
    static let meaningOnlyThreshold = 0.9

    /// How many notes contain each word, and how many notes there are.
    let documentFrequency: [String: Int]
    let documentCount: Int
    /// The average note's embedding, subtracted before comparing meaning.
    private let mean: [Double]?

    /// - Parameter centring: subtract the average note's embedding before comparing meaning. Off by
    ///   default: measured on 10 December 2026 it did not separate related notes better (AUC 0.900
    ///   with it, 0.909 without) and found fewer real links. Kept for future tuning.
    init(corpus: [TextFeatures], centring: Bool = false) {
        var frequency: [String: Int] = [:]
        for features in corpus {
            for word in features.keywords {
                frequency[word, default: 0] += 1
            }
        }
        documentFrequency = frequency
        documentCount = corpus.count

        let embeddings = corpus.compactMap(\.embedding)
        if centring, embeddings.count >= Self.centringMinimumNotes, let width = embeddings.first?.count, embeddings.allSatisfy({ $0.count == width }) {
            var sum = [Double](repeating: 0, count: width)
            for vector in embeddings {
                for index in 0..<width { sum[index] += Double(vector[index]) }
            }
            mean = sum.map { $0 / Double(embeddings.count) }
        } else {
            mean = nil
        }
    }

    func score(_ a: TextFeatures, _ b: TextFeatures) -> Double {
        Self.meaningWeight * meaning(a, b) + Self.wordsWeight * wordScore(a.keywords, b.keywords)
    }

    /// A suggested link needs a shared distinctive word, or meaning on its own that is very close.
    /// Never the embedding plus one generic word.
    func hasEvidence(_ a: TextFeatures, _ b: TextFeatures) -> Bool {
        !sharedKeywords(a.keywords, b.keywords).isEmpty || meaning(a, b) >= Self.meaningOnlyThreshold
    }

    /// Cosine of the two embeddings, centred when that was asked for.
    func meaning(_ a: TextFeatures, _ b: TextFeatures) -> Double {
        guard let mean, let ea = a.embedding, let eb = b.embedding, ea.count == mean.count, eb.count == mean.count else {
            return Self.cosine(a.embedding, b.embedding)
        }
        return Self.cosine(
            zip(ea, mean).map { Float(Double($0) - $1) },
            zip(eb, mean).map { Float(Double($0) - $1) }
        )
    }

    /// Distinctive words both notes use, most distinctive first. Used for "Both mention …".
    func sharedKeywords(_ a: Set<String>, _ b: Set<String>) -> [String] {
        a.intersection(b)
            .filter { weight($0) > 0 }
            .sorted { weight($0) > weight($1) || (weight($0) == weight($1) && $0 < $1) }
    }

    /// Inverse document frequency: a word in every note weighs nothing, rarer words weigh more.
    func weight(_ word: String) -> Double {
        let frequency = documentFrequency[word] ?? 0
        if documentCount >= Self.commonMinimumNotes, Double(frequency) / Double(documentCount) > Self.commonShare {
            return 0
        }
        return max(0, log(Double(documentCount + 1) / Double(frequency + 1)))
    }

    func wordScore(_ a: Set<String>, _ b: Set<String>) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        let shared = a.intersection(b).reduce(0.0) { $0 + pow(weight($1), 2) }
        let normA = a.reduce(0.0) { $0 + pow(weight($1), 2) }.squareRoot()
        let normB = b.reduce(0.0) { $0 + pow(weight($1), 2) }.squareRoot()
        guard normA > 0, normB > 0 else { return 0 }
        return shared / (normA * normB)
    }

    static func cosine(_ a: [Float]?, _ b: [Float]?) -> Double {
        guard let a, let b, a.count == b.count, !a.isEmpty else { return 0 }
        var dot: Double = 0
        var normA: Double = 0
        var normB: Double = 0
        for index in a.indices {
            let x = Double(a[index])
            let y = Double(b[index])
            dot += x * y
            normA += x * x
            normB += y * y
        }
        guard normA > 0, normB > 0 else { return 0 }
        return dot / (normA.squareRoot() * normB.squareRoot())
    }
}
