import Foundation
import os

/// The work that follows a save: features, sorting, linking. Runs in the background,
/// one note at a time so a category made for one note is there for the next. Never fails
/// loudly: anything that goes wrong leaves the note in Inbox.
final class NoteProcessor {
    struct Outcome {
        var chip: ChipState = .inbox
        var related: RelatedNote?
        var secondary: [String] = []
        var createdCategory: String?
        var topic: String?
        /// The model's judgement, when it was asked.
        var fit: SortingFit?
        /// The note was too short or empty of meaning to sort.
        var gated = false
        /// How close the note was to each category's notes, by name (for tuning).
        var categoryScores: [String: Double] = [:]
        var links: [Linker.Suggestion] = []
        var usedAppleIntelligence = false
        var sortMilliseconds = 0
    }

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "Processing")

    private let store: NoteStore
    private let extractor = FeatureExtractor()
    private let sorter = FoundationModelSorter()
    private let linker: Linker
    private var tail: Task<Void, Never>?

    init(store: NoteStore) {
        self.store = store
        linker = Linker(store: store, threshold: { Tuning.linkThreshold })
    }

    /// Gets the model ready while the user is still capturing.
    func prewarm() {
        guard SortingStatus.current.usesAppleIntelligence else { return }
        sorter.prewarm()
    }

    func process(_ note: Note) async -> Outcome {
        let previous = tail
        let work = Task { () -> Outcome in
            await previous?.value
            return await self.run(note)
        }
        tail = Task { _ = await work.value }
        return await work.value
    }

    /// After the user edits a note: refresh its features and look for new related notes. Its
    /// categories are left alone, and existing links are kept.
    func noteEdited(_ noteID: UUID) async {
        let previous = tail
        let work = Task {
            await previous?.value
            guard let note = (try? self.store.note(id: noteID)) ?? nil, !note.isDeleted else { return }
            let features = await self.extractor.features(for: note.text)
            try? self.store.setFeatures(features, for: noteID)
            let corpus = (try? self.store.featureRecords()) ?? []
            self.linker.link(noteID, features: features, corpus: corpus)
        }
        tail = work
        await work.value
    }

    /// A one-off review after the sorting rules changed: looks again at notes the AI filed and the
    /// user never touched.
    /// Fragments, notes the model now calls unclear, and unsure notes their category's notes don't
    /// support go back to Inbox. Nothing is moved between categories.
    /// - Parameter clarity: the model's judgement of a note, or nil when it isn't available.
    /// - Returns: the notes sent back to Inbox.
    func reviewAIFiling(clarity: (String) async -> SortingFit?) async -> [UUID] {
        let notes = (try? store.aiFiledNotesWithoutUserDecision()) ?? []
        let corpus = (try? store.featureRecords()) ?? []
        let similarity = Similarity(corpus: corpus.map(\.features))
        var moved: [UUID] = []
        for note in notes {
            let unsortable: Bool
            if !SortingGate.allowsSorting(note.text) {
                unsortable = true
            } else {
                switch await clarity(note.text) {
                case .none?:
                    unsortable = true
                case .weak?:
                    let features = corpus.first { $0.noteID == note.id }?.features ?? .empty
                    let others = corpus.filter { $0.noteID != note.id }
                    let scores = SimilaritySorter.categoryScores(for: features, corpus: others, similarity: similarity)
                    let current = (try? store.primaryCategory(of: note.id))?.id
                    unsortable = current.map { (scores[$0] ?? 0) < Tuning.weakFitFloor } ?? false
                case .clear?, nil:
                    unsortable = false
                }
            }
            if unsortable, (try? store.clearAISorting(note.id)) == true {
                moved.append(note.id)
            }
        }
        if !moved.isEmpty {
            Self.log.info("Sent \(moved.count) AI-filed notes back to Inbox")
        }
        return moved
    }

    /// Runs the review once, using Apple Intelligence when it's on. Marked done only after a review
    /// with the model, so a Mac without it reviews fragments now and the rest later.
    func reviewAIFilingOnce() async {
        let key = "aiFilingReviewVersion"
        guard UserDefaults.standard.integer(forKey: key) < 1 else { return }
        let modelAvailable = SortingStatus.current.usesAppleIntelligence
        _ = await reviewAIFiling { [sorter] text in
            guard modelAvailable else { return nil }
            return try? await sorter.clarity(of: text)
        }
        if modelAvailable {
            UserDefaults.standard.set(1, forKey: key)
        }
    }

    #if DEBUG
    /// Evaluation only: files a note without sorting, so later notes have neighbours to compare to.
    func seed(_ note: Note, in categoryID: UUID) async {
        let features = await extractor.features(for: note.text)
        try? store.setFeatures(features, for: note.id)
        _ = try? store.applySorting(noteID: note.id, primary: categoryID, secondary: [])
    }
    #endif

    /// Works out features for notes that have none: notes from before features existed, and every
    /// note after a migration that changes how features are made. Then links them again, oldest
    /// first. Notes are not re-sorted.
    func backfillFeatures() async {
        let missing = (try? store.notesMissingFeatures()) ?? []
        guard !missing.isEmpty else { return }
        var computed: [(UUID, TextFeatures)] = []
        for note in missing {
            let features = await extractor.features(for: note.text)
            try? store.setFeatures(features, for: note.id)
            computed.append((note.id, features))
        }
        let corpus = (try? store.featureRecords()) ?? []
        for (noteID, features) in computed {
            linker.link(noteID, features: features, corpus: corpus)
        }
        Self.log.info("Worked out features and links for \(missing.count) notes")
    }

    // MARK: Steps

    private func run(_ note: Note) async -> Outcome {
        var outcome = Outcome()
        let features = await extractor.features(for: note.text)
        guard exists(note.id) else { return outcome }
        try? store.setFeatures(features, for: note.id)

        let corpus = (try? store.featureRecords()) ?? []
        let others = corpus.filter { $0.noteID != note.id }
        let categories = (try? store.categories()) ?? []
        let similarity = Similarity(corpus: corpus.map(\.features))
        let scores = SimilaritySorter.categoryScores(for: features, corpus: others, similarity: similarity)
        for category in categories {
            if let score = scores[category.id] { outcome.categoryScores[category.name] = score }
        }

        let started = Date.now
        let status = SortingStatus.current
        outcome.usedAppleIntelligence = status.usesAppleIntelligence
        if !SortingGate.allowsSorting(note.text) {
            outcome.gated = true
        } else if status.usesAppleIntelligence {
            let examples = relevantExamples(for: features, corpus: others, similarity: similarity)
            let evidence = SimilaritySorter.categoriesWithEvidence(for: features, corpus: others, similarity: similarity)
            await sortWithModel(note, categories: categories, examples: examples, scores: scores, evidence: evidence, into: &outcome)
        } else if let best = SimilaritySorter.bestCategory(scores: scores, threshold: Tuning.similaritySortThreshold) {
            apply(note.id, primary: best, secondary: [])
        }
        outcome.sortMilliseconds = Int(Date.now.timeIntervalSince(started) * 1000)
        guard exists(note.id) else { return outcome }

        // Whatever is filed now, including a choice the user made while sorting ran.
        let current = try? store.primaryCategory(of: note.id)
        outcome.chip = current.map(ChipState.filed) ?? .inbox

        outcome.links = linker.link(note.id, features: features, corpus: corpus)
        outcome.related = related(to: outcome.links, newNoteCategory: current?.id, corpus: corpus, categories: categories)
        return outcome
    }

    /// The user's recent re-filings that resemble this note. Unrelated ones would only pull the
    /// small model toward the wrong category.
    private func relevantExamples(for features: TextFeatures, corpus: [NoteFeatureRecord], similarity: Similarity) -> [SortingExample] {
        let recent = (try? store.correctionExamples()) ?? []
        let byID = Dictionary(uniqueKeysWithValues: corpus.map { ($0.noteID, $0.features) })
        return recent
            .compactMap { example in byID[example.noteID].map { (example, similarity.score(features, $0)) } }
            .filter { $0.1 >= Tuning.exampleThreshold }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }

    private func sortWithModel(_ note: Note, categories: [Category], examples: [SortingExample], scores: [UUID: Double], evidence: Set<UUID>, into outcome: inout Outcome) async {
        let names = categories.map(\.name)
        let fit: SortingFit
        let response: SortingResponse
        do {
            fit = try await sorter.clarity(of: note.text)
            outcome.fit = fit
            // Unsorted is the right answer for a fragment; no need to ask about categories.
            guard fit != .none else { return }
            response = try await sorter.sort(note: note.text, categories: names, examples: examples)
        } catch {
            Self.log.error("Sorting failed, note stays in Inbox: \(String(describing: error))")
            return
        }
        outcome.topic = response.topic

        let scoresByName = Dictionary(uniqueKeysWithValues: categories.map { ($0.name, scores[$0.id] ?? 0) })
        let decision = SortingRules.decide(
            fit: fit,
            category: response.category,
            alsoIn: response.alsoIn,
            existing: names,
            allowNew: true,
            scores: scoresByName,
            evidence: Set(categories.filter { evidence.contains($0.id) }.map(\.name)),
            weakFloor: Tuning.weakFitFloor,
            reuseFloor: Tuning.reuseFloor
        )
        let byName = Dictionary(uniqueKeysWithValues: categories.map { ($0.name, $0) })
        let secondary = SortingRules.confirmSecondaries(decision.secondary, scores: scoresByName, threshold: Tuning.secondaryThreshold)

        // Don't create a category for a note that is gone or that the user has already filed.
        guard exists(note.id), (try? store.hasUserDecision(for: note.id)) == false else { return }

        let primaryID: UUID?
        switch decision.primary {
        case .existing(let name):
            primaryID = byName[name]?.id
        case .new(let name):
            let created = try? store.createCategory(named: name, createdBy: .ai)
            primaryID = created?.id
            outcome.createdCategory = created?.name
        case .inbox:
            primaryID = nil
        }
        guard let primaryID else { return }
        apply(note.id, primary: primaryID, secondary: secondary.compactMap { byName[$0]?.id })
        outcome.secondary = secondary
    }

    private func apply(_ noteID: UUID, primary: UUID, secondary: [UUID]) {
        do {
            try store.applySorting(noteID: noteID, primary: primary, secondary: secondary)
        } catch {
            Self.log.error("Could not file note: \(String(describing: error))")
        }
    }

    private func related(to links: [Linker.Suggestion], newNoteCategory: UUID?, corpus: [NoteFeatureRecord], categories: [Category]) -> RelatedNote? {
        let records = Dictionary(uniqueKeysWithValues: corpus.map { ($0.noteID, $0) })
        let names = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0.name) })
        let pick = RelatedNotes.crossCategory(
            newNoteCategory: newNoteCategory,
            suggestions: links.map { (noteID: $0.noteID, score: $0.score) },
            categoryOf: { records[$0]?.primaryCategoryID }
        )
        guard let pick, let record = records[pick], let categoryID = record.primaryCategoryID,
              let categoryName = names[categoryID] ?? (try? store.category(id: categoryID))?.name else { return nil }
        return RelatedNote(noteID: pick, text: RelatedNotes.title(of: record.text), categoryName: categoryName)
    }

    private func exists(_ noteID: UUID) -> Bool {
        ((try? store.note(id: noteID)) ?? nil) != nil
    }
}
