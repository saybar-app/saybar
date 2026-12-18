import Foundation
import Speech

/// v1 transcribes English only. Use the user's own English variant when they have one.
nonisolated enum SpeechLocale {
    static let fallback = Locale(identifier: "en_US")

    static func choose(current: Locale, supported: [Locale]) -> Locale {
        let english = supported.filter { $0.language.languageCode == .english }
        if current.language.languageCode == .english,
           let region = current.region,
           let match = english.first(where: { $0.region == region }) {
            return match
        }
        return english.first { $0.region == fallback.region } ?? fallback
    }

    static func resolve() async -> Locale {
        choose(current: .current, supported: await SpeechTranscriber.supportedLocales)
    }
}
