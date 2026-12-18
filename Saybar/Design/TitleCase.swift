import Foundation

nonisolated enum TitleCase {
    /// Capitalises each all-lowercase word and leaves the rest alone, so "trip" shows as "Trip"
    /// and "iOS ideas" as "iOS Ideas". Only for display; the stored name never changes.
    static func apply(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false)
            .map { word in
                guard let first = word.first, word == word.lowercased() else { return String(word) }
                return first.uppercased() + word.dropFirst()
            }
            .joined(separator: " ")
    }
}

extension Category {
    /// The name as shown in the interface: Title Case.
    nonisolated var displayName: String { TitleCase.apply(name) }
}
