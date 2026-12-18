import Foundation
import NaturalLanguage

/// Works out a note's features off the main actor. Holds Apple's sentence-embedding model,
/// which is loaded once.
actor FeatureExtractor {
    private lazy var sentenceEmbedding = NLEmbedding.sentenceEmbedding(for: .english)

    func features(for text: String) -> TextFeatures {
        let vector = sentenceEmbedding?.vector(for: text).map { $0.map(Float.init) }
        return TextFeatures(embedding: vector, keywords: KeywordExtractor.linkKeywords(in: text))
    }
}
