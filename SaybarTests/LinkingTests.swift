import Foundation
import Testing
@testable import Saybar

struct SimilarityTests {
    func corpus(_ sets: [Set<String>]) -> [TextFeatures] {
        sets.map { TextFeatures(embedding: nil, keywords: $0) }
    }

    @Test func cosineOfIdenticalAndOppositeVectors() {
        #expect(abs(Similarity.cosine([1, 2, 3], [1, 2, 3]) - 1) < 1e-9)
        #expect(abs(Similarity.cosine([1, 0], [-1, 0]) + 1) < 1e-9)
        #expect(Similarity.cosine([1, 0], [0, 1]) == 0)
        #expect(Similarity.cosine(nil, [1]) == 0)
        #expect(Similarity.cosine([1, 2], [1]) == 0)
    }

    @Test func rareSharedWordsCountMoreThanCommonOnes() {
        let similarity = Similarity(corpus: corpus([["lisbon", "idea"], ["idea", "app"], ["idea", "podcast"], ["lisbon", "hotel"], ["idea", "feature"], ["milk"]]))
        #expect(similarity.weight("lisbon") > similarity.weight("idea"))
        let viaRare = similarity.wordScore(["lisbon", "flight"], ["lisbon", "hotel"])
        let viaCommon = similarity.wordScore(["idea", "flight"], ["idea", "hotel"])
        #expect(viaRare > viaCommon)
    }

    @Test func aWordInEveryNoteWeighsNothing() {
        let similarity = Similarity(corpus: corpus([["work", "game"], ["work", "vid"], ["work", "hora"]]))
        #expect(similarity.weight("work") == 0)
        #expect(similarity.weight("game") > 0)
    }

    @Test func commonWordsAreIgnoredOnceThereAreTenNotes() {
        // "plan" is in 4 of 10 notes (40%); "lisbon" in 2.
        var sets: [Set<String>] = [["plan", "lisbon"], ["plan", "lisbon"], ["plan", "a"], ["plan", "b"]]
        sets += [["c"], ["d"], ["e"], ["f"], ["g"], ["h"]]
        let similarity = Similarity(corpus: corpus(sets))
        #expect(similarity.weight("plan") == 0)
        #expect(similarity.weight("lisbon") > 0)
        // Below ten notes, the same share still counts a little.
        let small = Similarity(corpus: corpus(Array(sets.prefix(9))))
        #expect(small.weight("plan") > 0)
    }

    @Test func notesWithNothingInCommonScoreZeroOnWords() {
        let similarity = Similarity(corpus: corpus([["milk"], ["report"]]))
        #expect(similarity.wordScore(["milk", "egg"], ["report", "friday"]) == 0)
        #expect(similarity.wordScore([], ["report"]) == 0)
    }

    @Test func scoreIsHalfMeaningHalfWords() {
        let a = TextFeatures(embedding: [1, 0], keywords: ["lisbon"])
        let b = TextFeatures(embedding: [0, 1], keywords: ["lisbon"])
        let c = TextFeatures(embedding: [1, 0], keywords: ["milk"])
        let similarity = Similarity(corpus: [a, b, c])
        #expect(abs(similarity.score(a, b) - 0.5) < 1e-9)
        #expect(abs(similarity.score(a, c) - 0.5) < 1e-9)
    }

    @Test func aLinkNeedsADistinctiveSharedWordOrVeryCloseMeaning() {
        // "work" is in every note; "game" only in two.
        var notes = (0..<10).map { TextFeatures(embedding: nil, keywords: ["work", "w\($0)"]) }
        let stage = TextFeatures(embedding: nil, keywords: ["work", "stage"])
        let starling = TextFeatures(embedding: nil, keywords: ["work", "game", "starling"])
        let maze = TextFeatures(embedding: nil, keywords: ["work", "game", "maze"])
        notes += [stage, starling, maze]
        let similarity = Similarity(corpus: notes)
        #expect(!similarity.hasEvidence(stage, starling))
        #expect(similarity.hasEvidence(starling, maze))

        let twinA = TextFeatures(embedding: [1, 0.01], keywords: ["alpha"])
        let twinB = TextFeatures(embedding: [1, 0.012], keywords: ["beta"])
        let meaningOnly = Similarity(corpus: [twinA, twinB])
        #expect(meaningOnly.hasEvidence(twinA, twinB))
    }

    @Test func centringRemovesWhatEveryNoteShares() {
        // Every vector has the same large component, as short English sentences do.
        var notes: [TextFeatures] = []
        for index in 0..<12 {
            let angle = Double(index) / 12 * 2 * .pi
            notes.append(TextFeatures(embedding: [10, Float(cos(angle)), Float(sin(angle))], keywords: []))
        }
        let similarity = Similarity(corpus: notes, centring: true)
        // Raw cosine says nearly identical; centred, opposite notes are opposite.
        #expect(Similarity.cosine(notes[0].embedding, notes[6].embedding) > 0.95)
        #expect(similarity.meaning(notes[0], notes[6]) < -0.9)
        #expect(similarity.meaning(notes[0], notes[0]) > 0.99)
    }

    @Test func sharedKeywordsAreOnlyTheDistinctiveOnesMostDistinctiveFirst() {
        let similarity = Similarity(corpus: corpus([["idea", "lisbon"], ["idea"], ["idea"], ["idea", "lisbon"], ["idea", "trip"]]))
        #expect(similarity.sharedKeywords(["idea", "lisbon", "trip"], ["lisbon", "idea", "trip"]) == ["trip", "lisbon"])
    }
}

struct LinkRulesTests {
    let ids = (0..<8).map { _ in UUID() }

    @Test func keepsOnlyCandidatesAboveTheThresholdStrongestFirst() {
        let candidates = [0.2, 0.5, 0.35, 0.31].enumerated().map { LinkRules.Candidate(noteID: ids[$0.offset], score: $0.element, hasEvidence: true) }
        let chosen = LinkRules.suggestions(from: candidates, threshold: 0.32)
        #expect(chosen.map(\.noteID) == [ids[1], ids[2]])
    }

    @Test func candidatesWithoutEvidenceNeverLink() {
        let candidates = [LinkRules.Candidate(noteID: ids[0], score: 0.9, hasEvidence: false), LinkRules.Candidate(noteID: ids[1], score: 0.4, hasEvidence: true)]
        #expect(LinkRules.suggestions(from: candidates, threshold: 0.3).map(\.noteID) == [ids[1]])
    }

    @Test func capsAtFivePerNote() {
        let candidates = ids.map { LinkRules.Candidate(noteID: $0, score: 0.9, hasEvidence: true) }
        #expect(LinkRules.suggestions(from: candidates, threshold: 0.3).count == 5)
    }

    @Test func leavesRoomOnlyForWhatTheNoteHasLeft() {
        let candidates = ids.map { LinkRules.Candidate(noteID: $0, score: 0.9, hasEvidence: true) }
        #expect(LinkRules.suggestions(from: candidates, threshold: 0.3, limit: 2).count == 2)
        #expect(LinkRules.suggestions(from: candidates, threshold: 0.3, limit: 0).isEmpty)
    }

    @Test func skipsNotesThatAlreadyHaveFiveSuggestions() {
        let candidates = [LinkRules.Candidate(noteID: ids[0], score: 0.9, hasEvidence: true), LinkRules.Candidate(noteID: ids[1], score: 0.8, hasEvidence: true)]
        let chosen = LinkRules.suggestions(from: candidates, threshold: 0.3, existingSuggestionCounts: [ids[0]: 5, ids[1]: 4])
        #expect(chosen.map(\.noteID) == [ids[1]])
    }

    @Test func thresholdIsInclusive() {
        let chosen = LinkRules.suggestions(from: [LinkRules.Candidate(noteID: ids[0], score: 0.32, hasEvidence: true)], threshold: 0.32)
        #expect(chosen.count == 1)
    }
}

struct KeywordExtractorTests {
    @Test func linkKeywordsAreNounsNamesAndAdjectives() {
        #expect(KeywordExtractor.linkKeywords(in: "Work on the Starling game.") == ["starling", "game"])
        #expect(KeywordExtractor.linkKeywords(in: "Work on the stage setup.") == ["stage"])
        #expect(KeywordExtractor.linkKeywords(in: "Book the train tickets.") == ["train", "ticket"])
    }

    @Test func verbsAndGenericPlanningWordsAreNotLinkKeywords() {
        let words = KeywordExtractor.linkKeywords(in: "Plan the work list and check the stuff for the new idea")
        for generic in ["plan", "work", "list", "check", "stuff", "idea", "new"] {
            #expect(!words.contains(generic), "\(generic)")
        }
    }

    @Test func contentWordsStillIncludeVerbsForTheGate() {
        #expect(KeywordExtractor.contentWords(in: "Learn about Vim macros.").contains("learn"))
        #expect(KeywordExtractor.contentWords(in: "Well, this could be.").isEmpty)
    }

    @Test func dropsFillerWordsAndShortWords() {
        let words = KeywordExtractor.linkKeywords(in: "Remember to call him on Thursday, it is a new thing")
        for filler in ["remember", "call", "thursday", "new", "is", "thing"] {
            #expect(!words.contains(filler), "\(filler)")
        }
    }

    @Test func placeNamesAreKeywords() {
        #expect(KeywordExtractor.linkKeywords(in: "Look up hotels near the old town in Lisbon").contains("lisbon"))
    }
}

struct SimilaritySorterTests {
    let travel = UUID()
    let work = UUID()

    func record(_ category: UUID?, _ keywords: Set<String>) -> NoteFeatureRecord {
        NoteFeatureRecord(noteID: UUID(), text: "", features: TextFeatures(embedding: nil, keywords: keywords), primaryCategoryID: category)
    }

    @Test func filesNextToTheClosestNotes() {
        let corpus = [record(travel, ["lisbon", "flight"]), record(travel, ["hotel", "lisbon"]), record(work, ["report", "priya"]), record(nil, ["milk"]), record(nil, ["bill"]), record(nil, ["gift"])]
        let similarity = Similarity(corpus: corpus.map(\.features))
        let scores = SimilaritySorter.categoryScores(for: TextFeatures(embedding: nil, keywords: ["lisbon", "tripod"]), corpus: corpus, similarity: similarity)
        #expect(scores[travel] ?? 0 > scores[work] ?? 0)
        #expect(SimilaritySorter.bestCategory(scores: scores, threshold: 0.05) == travel)
        #expect(scores.count == 2)
    }

    @Test func evidenceMeansSharingADistinctiveWordWithANoteInTheCategory() {
        let corpus = [record(travel, ["lisbon", "flight"]), record(travel, ["hotel", "lisbon"]), record(work, ["report", "priya"]), record(nil, ["milk"]), record(nil, ["bill"]), record(nil, ["gift"])]
        let similarity = Similarity(corpus: corpus.map(\.features))
        let evidence = SimilaritySorter.categoriesWithEvidence(for: TextFeatures(embedding: nil, keywords: ["lisbon", "tripod"]), corpus: corpus, similarity: similarity)
        #expect(evidence == [travel])
    }

    @Test func staysInInboxWhenNothingIsClose() {
        #expect(SimilaritySorter.bestCategory(scores: [travel: 0.1, work: 0.2], threshold: 0.3) == nil)
        #expect(SimilaritySorter.bestCategory(scores: [:], threshold: 0.3) == nil)
    }
}

struct RelatedNotesTests {
    let shopping = UUID()
    let travel = UUID()

    @Test func showsOnlyARelatedNoteFromAnotherCategory() {
        let sameCategory = UUID()
        let otherCategory = UUID()
        let categories = [sameCategory: travel, otherCategory: shopping]
        let pick = RelatedNotes.crossCategory(
            newNoteCategory: travel,
            suggestions: [(noteID: sameCategory, score: 0.9), (noteID: otherCategory, score: 0.4)],
            categoryOf: { categories[$0] }
        )
        #expect(pick == otherCategory)
    }

    @Test func notesInInboxNeverCountAsAnotherCategory() {
        let inboxNote = UUID()
        let pick = RelatedNotes.crossCategory(newNoteCategory: travel, suggestions: [(noteID: inboxNote, score: 0.9)], categoryOf: { _ in nil })
        #expect(pick == nil)
    }

    @Test func titlesAreTheFirstLineCutAtAWord() {
        #expect(RelatedNotes.title(of: "Buy a tripod\nand a bag") == "Buy a tripod")
        let long = "Look up hotels near the old town in Lisbon before booking anything"
        let title = RelatedNotes.title(of: long)
        #expect(title.hasSuffix("…"))
        #expect(title.count <= RelatedNotes.titleLength + 1)
        #expect(!title.contains("bookin…"))
    }
}
