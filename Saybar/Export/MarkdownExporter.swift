import Foundation

/// Every note as its own Markdown file: the text, its
/// categories and where it came from up front, and the notes it's linked to as `[[links]]`, so
/// the export opens well in other note apps. Only links the user made or confirmed are kept.
nonisolated enum MarkdownExporter {
    struct File: Equatable, Sendable {
        let name: String
        let contents: String
    }

    struct Entry: Sendable {
        let note: Note
        let categories: [String]
    }

    static func files(for entries: [Entry], links: [(UUID, UUID)], timeZone: TimeZone = .current) -> [File] {
        let sorted = entries.sorted { $0.note.createdAt < $1.note.createdAt }
        var names: [UUID: String] = [:]
        var taken = Set<String>()
        for entry in sorted {
            let base = baseName(for: entry.note, timeZone: timeZone)
            var name = base
            var counter = 2
            while taken.contains(name.lowercased()) {
                name = "\(base) \(counter)"
                counter += 1
            }
            taken.insert(name.lowercased())
            names[entry.note.id] = name
        }
        var linked: [UUID: [UUID]] = [:]
        for (a, b) in links {
            linked[a, default: []].append(b)
            linked[b, default: []].append(a)
        }
        return sorted.map { entry in
            let related = (linked[entry.note.id] ?? []).compactMap { names[$0] }.sorted()
            return File(name: names[entry.note.id, default: "Note"] + ".md", contents: contents(of: entry, related: related))
        }
    }

    static func contents(of entry: Entry, related: [String]) -> String {
        let iso = ISO8601DateFormatter()
        var lines = [
            "---",
            "created: \(iso.string(from: entry.note.createdAt))",
            "source: \(entry.note.source.rawValue)",
            "categories: [\(entry.categories.map(quoted).joined(separator: ", "))]",
            "---",
            "",
            entry.note.text.trimmingCharacters(in: .whitespacesAndNewlines),
        ]
        if !related.isEmpty {
            lines += ["", "Related: " + related.map { "[[\($0)]]" }.joined(separator: ", ")]
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// "2026-12-10 0013 Fix the crash in the application": sortable, readable, safe on any disk.
    static func baseName(for note: Note, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HHmm"
        let words = note.text
            .components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined()
            .split(whereSeparator: \.isWhitespace)
            .prefix(maximumTitleWords)
            .joined(separator: " ")
        return words.isEmpty ? formatter.string(from: note.createdAt) : "\(formatter.string(from: note.createdAt)) \(words)"
    }

    static let maximumTitleWords = 8

    private static func quoted(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
