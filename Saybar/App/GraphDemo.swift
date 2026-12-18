#if DEBUG
import AppKit

/// Debug builds only: a graph of generated notes in a temporary in-memory store, for checking
/// that the graph stays smooth at scale. Never touches real notes.
enum GraphDemo {
    private static var window: NotesWindowController?

    static func open(noteCount: Int, benchmarkURL: URL?, listBenchmarkURL: URL? = nil, panBenchmarkURL: URL? = nil) {
        guard let store = try? NoteStore.inMemory() else { return }
        fill(store, noteCount: noteCount)
        let model = NotesModel(store: store, processor: NoteProcessor(store: store))
        model.mode = listBenchmarkURL == nil ? .graph : .list
        let controller = NotesWindowController(model: model)
        window = controller
        controller.show()

        if let listBenchmarkURL {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                if let window = controller.debugWindow { ListScrollBenchmark.run(in: window, output: listBenchmarkURL) }
            }
            return
        }

        guard let benchmarkURL else { return }
        GraphCanvas.debugLayoutFinished = { view, layoutMs in
            GraphCanvas.debugLayoutFinished = nil
            // Let the settle animation finish before timing.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                var result = view.debugBenchmark()
                result["layoutMs"] = layoutMs
                result["nodes"] = Double(view.data.nodes.count)
                result["edges"] = Double(view.data.edges.count)
                if let data = try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]) {
                    try? data.write(to: benchmarkURL)
                }
                if let panBenchmarkURL { GraphPanBenchmark.run(on: view, output: panBenchmarkURL) }
            }
        }
    }

    private static let categoryNames = ["Work", "Home", "Family", "Friends", "Health", "Fitness", "Money", "Shopping", "Travel", "Ideas", "Learning", "Garden"]
    private static let words = ["plan", "call", "book", "fix", "buy", "write", "check", "read", "send", "try", "sort", "ask"]
    private static let things = ["report", "tripod", "flights", "dentist", "bike", "budget", "gift", "hotel", "podcast", "garden bed", "invoice", "course"]

    private static func fill(_ store: NoteStore, noteCount: Int) {
        var random = SeededRandom(seed: 2_026)
        let categories = categoryNames.map { try? store.createCategory(named: $0, createdBy: .ai) }.compactMap { $0 }
        var notesByCategory: [Int: [UUID]] = [:]
        var all: [UUID] = []
        try? store.db.transaction {
            for index in 0..<noteCount {
                let text = "\(words[random.next(words.count)].capitalized) the \(things[random.next(things.count)]) (\(index + 1))"
                // 45 minutes apart, so the list has a fortnight of day headers.
                let date = Date.now.addingTimeInterval(-Double(index) * 2_700)
                guard let note = try? store.createNote(text: text, source: index % 3 == 0 ? .voice : .typed, at: date) else { continue }
                all.append(note.id)
                guard random.next(100) >= 8 else { continue } // about 8% stay in Inbox
                // Skewed: a few big categories, many small.
                let primary = min(Int(Double(categories.count) * pow(random.unit(), 1.8)), categories.count - 1)
                var secondary: [UUID] = []
                if random.next(100) < 15 { secondary.append(categories[random.next(categories.count)].id) }
                _ = try? store.applySorting(noteID: note.id, primary: categories[primary].id, secondary: secondary.filter { $0 != categories[primary].id })
                notesByCategory[primary, default: []].append(note.id)
            }
            // About 1.2 links per note: mostly within a category, some across.
            for _ in 0..<(noteCount * 6 / 5) {
                let sameCategory = random.next(100) < 70
                let first: UUID
                let second: UUID
                if sameCategory, let bucket = notesByCategory.values.randomElement(using: &random), bucket.count > 1 {
                    first = bucket[random.next(bucket.count)]
                    second = bucket[random.next(bucket.count)]
                } else {
                    first = all[random.next(all.count)]
                    second = all[random.next(all.count)]
                }
                guard first != second else { continue }
                _ = try? store.suggestLink(between: first, and: second, score: 0.3 + random.unit() * 0.4)
                if random.next(100) < 10 { try? store.confirmLink(first, second) }
            }
        }
    }
}

/// SplitMix64, so the demo graph is the same every run.
private struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func next(_ upperBound: Int) -> Int {
        Int(next() % UInt64(upperBound))
    }

    mutating func unit() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }
}
#endif
