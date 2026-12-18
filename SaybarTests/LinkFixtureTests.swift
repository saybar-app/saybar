import Foundation
import Testing
@testable import Saybar

/// Linking checked against short, messy notes like real voice captures. Run with
/// `TEST_RUNNER_SAYBAR_PRINT_SCORES=1` to print every pair's score for tuning.
struct LinkFixtureTests {
    static let realNotes = [
        "work on the comet game", "work on the lumen app", "work on the next vid", "test 2", "qwe", "wee", "eee",
        "Remind me to work on the orbit application.", "Remind me to work on the Lumen application.",
        "To taste the payment integration.", "Work on the puzzle game.", "Work on the Comet game.", "Well, this could be.",
        "Work on the orbit application.lumen", "Send the request to Maya for the visa approval.",
        "Make the train tickets booking.", "Book the respective places on Tripnest.", "test the application note on the tablet.",
        "Learn about Vim macros.", "Book the train tickets.", "Book the events on Tripnest.", "Work on the maze game.",
        "Work on the Starling game.", "Prepare the stage setup marketing", "Work on the stage setup.",
        "Just keep it level and intermittent, serious. So you spoke", "anyway",
        "That's on the other side, right? Okay, I know personally, I never said.", "Fix the crash in the application.",
    ]

    static let mustLink = [
        ("Book the train tickets.", "Make the train tickets booking."),
        ("Book the events on Tripnest.", "Book the respective places on Tripnest."),
        ("Work on the Starling game.", "Work on the maze game."),
        ("Work on the puzzle game.", "Work on the maze game."),
        ("Remind me to work on the Lumen application.", "work on the lumen app"),
        ("Remind me to work on the orbit application.", "Work on the orbit application.lumen"),
        ("Work on the stage setup.", "Prepare the stage setup marketing"),
    ]

    static let mustNotLink = [
        ("Work on the stage setup.", "Work on the Comet game."),
        ("Work on the stage setup.", "Work on the puzzle game."),
        ("Work on the stage setup.", "Work on the Starling game."),
        ("Work on the stage setup.", "Work on the maze game."),
        ("Work on the stage setup.", "work on the next vid"),
        ("Work on the stage setup.", "Work on the orbit application.lumen"),
        ("Work on the stage setup.", "Remind me to work on the Lumen application."),
        ("Learn about Vim macros.", "Work on the Comet game."),
        ("Book the train tickets.", "Send the request to Maya for the visa approval."),
    ]

    static let twenty = [
        "Buy a tripod before the trip to Lisbon", "Idea: an app that files voice notes by itself", "Call mum about Sunday lunch",
        "Book flights to Lisbon for March", "Pick up milk, eggs and coffee beans", "Dentist appointment on Thursday at 4",
        "What if the toast showed related notes from other categories", "Send the quarterly report to Priya by Friday",
        "Try the new running route along the canal tomorrow morning", "Renew the car insurance before the 20th",
        "Podcast idea: interviews with people who changed careers after 40", "Ask the team about moving stand-up to 10am",
        "Get a birthday present for Anika, she likes pottery", "Pack the camera charger and the spare batteries for Lisbon",
        "Book a physio session for my knee", "Pay the electricity bill", "Remember to stretch after every run",
        "Feature idea: let people link two notes by dragging one onto the other", "Order more printer paper for the office",
        "Look up hotels near the old town in Lisbon",
    ]

    static let twentyMustLink = [
        ("Buy a tripod before the trip to Lisbon", "Pack the camera charger and the spare batteries for Lisbon"),
        ("Book flights to Lisbon for March", "Look up hotels near the old town in Lisbon"),
    ]

    static let twentyMustNotLink = [
        ("Dentist appointment on Thursday at 4", "Send the quarterly report to Priya by Friday"),
        ("Book flights to Lisbon for March", "Send the quarterly report to Priya by Friday"),
        ("Call mum about Sunday lunch", "Dentist appointment on Thursday at 4"),
        ("Book a physio session for my knee", "Order more printer paper for the office"),
    ]

    static func features(_ texts: [String]) async -> [String: TextFeatures] {
        let extractor = FeatureExtractor()
        var result: [String: TextFeatures] = [:]
        for text in texts {
            result[text] = await extractor.features(for: text)
        }
        return result
    }

    static func links(_ a: String, _ b: String, _ features: [String: TextFeatures], _ similarity: Similarity) -> Bool {
        guard let fa = features[a], let fb = features[b] else { return false }
        return similarity.hasEvidence(fa, fb) && similarity.score(fa, fb) >= LinkRules.defaultThreshold
    }

    static func printMatrix(_ texts: [String], _ features: [String: TextFeatures], _ similarity: Similarity) {
        guard ProcessInfo.processInfo.environment["SAYBAR_PRINT_SCORES"] != nil else { return }
        var rows: [(Double, String)] = []
        for (i, a) in texts.enumerated() {
            for b in texts[(i + 1)...] {
                guard let fa = features[a], let fb = features[b] else { continue }
                let score = similarity.score(fa, fb)
                let mark = similarity.hasEvidence(fa, fb) ? (score >= LinkRules.defaultThreshold ? "LINK" : "    ") : "  - "
                rows.append((score, String(format: "%.3f m%+.2f w%.2f %@ %@ <> %@ %@", score, similarity.meaning(fa, fb), similarity.wordScore(fa.keywords, fb.keywords), mark, a, b, similarity.sharedKeywords(fa.keywords, fb.keywords).description)))
            }
        }
        for row in rows.sorted(by: { $0.0 > $1.0 }).prefix(60) { print(row.1) }
    }

    @Test func messyNotesLinkOnRealTopicsOnly() async {
        let features = await Self.features(Self.realNotes)
        let similarity = Similarity(corpus: Self.realNotes.compactMap { features[$0] })
        Self.printMatrix(Self.realNotes, features, similarity)
        for (a, b) in Self.mustLink {
            let linked = Self.links(a, b, features, similarity)
            #expect(linked, "should link: \(a) <> \(b)")
        }
        for (a, b) in Self.mustNotLink {
            let linked = Self.links(a, b, features, similarity)
            #expect(!linked, "should not link: \(a) <> \(b)")
        }
    }

    @Test func twentyNotesLinkOnRealTopicsOnly() async {
        let features = await Self.features(Self.twenty)
        let similarity = Similarity(corpus: Self.twenty.compactMap { features[$0] })
        Self.printMatrix(Self.twenty, features, similarity)
        for (a, b) in Self.twentyMustLink {
            let linked = Self.links(a, b, features, similarity)
            #expect(linked, "should link: \(a) <> \(b)")
        }
        for (a, b) in Self.twentyMustNotLink {
            let linked = Self.links(a, b, features, similarity)
            #expect(!linked, "should not link: \(a) <> \(b)")
        }
    }

    @Test func editingANoteNeverTakesItPastFiveSuggestions() throws {
        let store = try NoteStore.inMemory()
        let source = try store.createNote(text: "source", source: .typed)
        var corpus: [NoteFeatureRecord] = []
        var related: [UUID] = []
        for index in 0..<8 {
            let note = try store.createNote(text: "starling \(index)", source: .typed)
            related.append(note.id)
            corpus.append(NoteFeatureRecord(noteID: note.id, text: note.text, features: TextFeatures(embedding: nil, keywords: ["starling", "k\(index)"]), primaryCategoryID: nil))
        }
        for index in 0..<30 {
            let note = try store.createNote(text: "other \(index)", source: .typed)
            corpus.append(NoteFeatureRecord(noteID: note.id, text: note.text, features: TextFeatures(embedding: nil, keywords: ["o\(index)"]), primaryCategoryID: nil))
        }
        let sourceFeatures = TextFeatures(embedding: nil, keywords: ["starling"])
        corpus.append(NoteFeatureRecord(noteID: source.id, text: "source", features: sourceFeatures, primaryCategoryID: nil))
        for id in related.prefix(4) {
            try store.suggestLink(between: source.id, and: id, score: 0.5)
        }

        let linker = Linker(store: store, threshold: { 0.05 })
        linker.link(source.id, features: sourceFeatures, corpus: corpus)

        #expect(try store.suggestedLinkCounts()[source.id] == 5)
    }
}

struct RelinkMigrationTests {
    @Test func versionThreeClearsAppSuggestionsAndKeywordsButKeepsUserLinks() throws {
        let connection = try SQLiteConnection.inMemory()
        for step in Migrations.steps where step.version <= 2 {
            try connection.execute(step.sql)
        }
        try connection.setUserVersion(2)
        for id in ["a", "b", "c", "d"] {
            try connection.run("INSERT INTO note (id, text, created_at, updated_at, source, keywords) VALUES (?, 'x', 0, 0, 'typed', 'work game')", [id])
        }
        try connection.execute("""
        INSERT INTO link VALUES ('a', 'b', 'ai', 0.5, 'suggested', 0);
        INSERT INTO link VALUES ('a', 'c', 'user', 0.4, 'confirmed', 0);
        INSERT INTO link VALUES ('a', 'd', 'user', 0.4, 'dismissed', 0);
        """)

        let store = try NoteStore(connection: connection)

        let remaining = try store.db.query("SELECT note_b_id, status FROM link ORDER BY note_b_id", []) { "\($0.string(0)):\($0.string(1))" }
        #expect(remaining == ["c:confirmed", "d:dismissed"])
        #expect(try store.notesMissingFeatures().count == 4)
    }

    @Test func backfillRelinksNotesThatLostTheirFeatures() async throws {
        let store = try NoteStore.inMemory()
        let texts = LinkFixtureTests.realNotes
        var ids: [String: UUID] = [:]
        for text in texts {
            ids[text] = try store.createNote(text: text, source: .voice).id
        }
        await NoteProcessor(store: store).backfillFeatures()

        let counts = try store.suggestedLinkCounts()
        #expect(counts.values.allSatisfy { $0 <= LinkRules.maximumSuggestions })
        let starling = try #require(ids["Work on the Starling game."])
        let maze = try #require(ids["Work on the maze game."])
        #expect(try store.link(between: starling, and: maze)?.status == .suggested)
        let stage = try #require(ids["Work on the stage setup."])
        let comet = try #require(ids["Work on the Comet game."])
        #expect(try store.link(between: stage, and: comet) == nil)
    }
}

/// Tuning aid: prints how well each setting separates related from unrelated notes.
/// Runs only with `TEST_RUNNER_SAYBAR_PRINT_SCORES=1`; it asserts nothing.
struct LinkTuningReport {
    /// Ground truth: the pairs in the twenty notes that are about the same thing.
    static let twentyRelated: Set<[String]> = [
        ["Buy a tripod before the trip to Lisbon", "Pack the camera charger and the spare batteries for Lisbon"],
        ["Buy a tripod before the trip to Lisbon", "Book flights to Lisbon for March"],
        ["Buy a tripod before the trip to Lisbon", "Look up hotels near the old town in Lisbon"],
        ["Book flights to Lisbon for March", "Pack the camera charger and the spare batteries for Lisbon"],
        ["Book flights to Lisbon for March", "Look up hotels near the old town in Lisbon"],
        ["Pack the camera charger and the spare batteries for Lisbon", "Look up hotels near the old town in Lisbon"],
        ["Idea: an app that files voice notes by itself", "What if the toast showed related notes from other categories"],
        ["Idea: an app that files voice notes by itself", "Feature idea: let people link two notes by dragging one onto the other"],
        ["What if the toast showed related notes from other categories", "Feature idea: let people link two notes by dragging one onto the other"],
        ["Try the new running route along the canal tomorrow morning", "Remember to stretch after every run"],
        ["Dentist appointment on Thursday at 4", "Book a physio session for my knee"],
        ["Renew the car insurance before the 20th", "Pay the electricity bill"],
        ["Send the quarterly report to Priya by Friday", "Ask the team about moving stand-up to 10am"],
    ]

    static func related(_ a: String, _ b: String) -> Bool {
        twentyRelated.contains([a, b]) || twentyRelated.contains([b, a])
    }

    @Test func printSeparation() async {
        guard ProcessInfo.processInfo.environment["SAYBAR_PRINT_SCORES"] != nil else { return }
        let notes = LinkFixtureTests.twenty
        let features = await LinkFixtureTests.features(notes)
        let real = await LinkFixtureTests.features(LinkFixtureTests.realNotes)
        for centring in [true, false] {
            let similarity = Similarity(corpus: notes.compactMap { features[$0] }, centring: centring)
            let realSimilarity = Similarity(corpus: LinkFixtureTests.realNotes.compactMap { real[$0] }, centring: centring)
            var positives: [Double] = []
            var negatives: [Double] = []
            var pairs: [(Double, Bool, Bool)] = []
            for (i, a) in notes.enumerated() {
                for b in notes[(i + 1)...] {
                    let score = similarity.score(features[a]!, features[b]!)
                    let evidence = similarity.hasEvidence(features[a]!, features[b]!)
                    pairs.append((score, evidence, Self.related(a, b)))
                    if Self.related(a, b) { positives.append(score) } else { negatives.append(score) }
                }
            }
            let auc = Double(positives.map { p in negatives.filter { $0 < p }.count }.reduce(0, +)) / Double(positives.count * negatives.count)
            print(String(format: "centring %@: twenty-note AUC %.3f", centring ? "on " : "off", auc))
            for threshold in stride(from: 0.10, through: 0.40, by: 0.02) {
                let chosen = pairs.filter { $0.1 && $0.0 >= threshold }
                let hits = chosen.filter(\.2).count
                let realOK = LinkFixtureTests.mustLink.filter { a, b in realSimilarity.hasEvidence(real[a]!, real[b]!) && realSimilarity.score(real[a]!, real[b]!) >= threshold }.count
                let realBad = LinkFixtureTests.mustNotLink.filter { a, b in realSimilarity.hasEvidence(real[a]!, real[b]!) && realSimilarity.score(real[a]!, real[b]!) >= threshold }.count
                print(String(format: "  threshold %.2f: twenty %2d links, %2d right of 13, %d wrong | messy must-link %d/%d, must-not %d", threshold, chosen.count, hits, chosen.count - hits, realOK, LinkFixtureTests.mustLink.count, realBad))
            }
        }
    }
}
