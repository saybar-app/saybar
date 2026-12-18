#if DEBUG
import AppKit

/// Debug builds only: a Notes window on a temporary in-memory store filled from a JSON file of
/// invented notes, so screenshots show the real window without anyone's real notes. The file has
/// `categories` (`name`, in colour order), `notes` (`id`, `text`, `category` or null, `source`,
/// `daysAgo`, `time` as "HH:mm") and `confirmedLinks` (`a`, `b` note ids). Never touches the real store.
enum DemoNotes {
    private static var window: NotesWindowController?

    static func open(from url: URL) async -> NotesWindowController? {
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let store = try? NoteStore.inMemory() else { return nil }
        let processor = NoteProcessor(store: store)

        var categories: [String: UUID] = [:]
        for entry in root["categories"] as? [[String: Any]] ?? [] {
            guard let name = entry["name"] as? String,
                  let category = try? store.createCategory(named: name, createdBy: .user) else { continue }
            categories[name] = category.id
        }

        var notes: [String: UUID] = [:]
        for entry in root["notes"] as? [[String: Any]] ?? [] {
            guard let text = entry["text"] as? String,
                  let note = try? store.createNote(text: text, source: entry["source"] as? String == "typed" ? .typed : .voice,
                                                   at: date(daysAgo: entry["daysAgo"] as? Int ?? 0, time: entry["time"] as? String)) else { continue }
            if let id = entry["id"] as? String { notes[id] = note.id }
            if let name = entry["category"] as? String, let categoryID = categories[name] {
                _ = try? store.applySorting(noteID: note.id, primary: categoryID, secondary: [])
            }
        }
        // Features and suggested links are worked out the way the app does for notes without them.
        await processor.backfillFeatures()
        for pair in root["confirmedLinks"] as? [[String: String]] ?? [] {
            if let a = pair["a"].flatMap({ notes[$0] }), let b = pair["b"].flatMap({ notes[$0] }) {
                try? store.linkByUser(a, b)
            }
        }

        let controller = NotesWindowController(model: NotesModel(store: store, processor: processor))
        window = controller
        controller.show()
        return controller
    }

    /// The note's day relative to today at its time of day; a time later than now moves to yesterday.
    private static func date(daysAgo: Int, time: String?) -> Date {
        let calendar = Calendar.current
        let parts = (time ?? "09:00").split(separator: ":").compactMap { Int($0) }
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now
        var date = calendar.date(bySettingHour: parts.first ?? 9, minute: parts.count > 1 ? parts[1] : 0, second: 0, of: day) ?? day
        if date > .now { date = calendar.date(byAdding: .day, value: -1, to: date) ?? date }
        return date
    }
}
#endif
