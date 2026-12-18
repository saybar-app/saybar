import Foundation

/// Writes every live note into a new dated folder inside `folder`, as Markdown.
enum NoteExport {
    static func exportAll(from store: NoteStore, into folder: URL, now: Date = .now) throws -> (folder: URL, count: Int) {
        let notes = try store.notes()
        let categories = Dictionary(uniqueKeysWithValues: try store.categories().map { ($0.id, $0.displayName) })
        let assignments = Dictionary(grouping: try store.allAssignments(), by: \.noteID)
        let entries = notes.map { note in
            MarkdownExporter.Entry(
                note: note,
                categories: (assignments[note.id] ?? [])
                    .sorted { $0.isPrimary && !$1.isPrimary }
                    .compactMap { categories[$0.categoryID] }
            )
        }
        let links = try store.activeLinks()
            .filter { $0.status == .confirmed || $0.origin == .user }
            .map { ($0.noteAID, $0.noteBID) }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HHmm"
        let base = Strings.Settings.exportFolderName(formatter.string(from: now))
        var destination = folder.appending(path: base, directoryHint: .isDirectory)
        var counter = 2
        while FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) {
            destination = folder.appending(path: "\(base) \(counter)", directoryHint: .isDirectory)
            counter += 1
        }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let files = MarkdownExporter.files(for: entries, links: links)
        for file in files {
            try Data(file.contents.utf8).write(to: destination.appending(path: file.name), options: .atomic)
        }
        return (destination, files.count)
    }
}
