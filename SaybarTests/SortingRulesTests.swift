import Foundation
import Testing
@testable import Saybar

struct SortingRulesTests {
    let existing = ["Shopping", "Work", "Ideas", "Money"]

    @Test func prefersAnExistingCategoryIgnoringCaseAndPlural() {
        #expect(SortingRules.decide(category: "shopping", alsoIn: [], existing: existing, allowNew: true).primary == .existing("Shopping"))
        #expect(SortingRules.decide(category: "Idea", alsoIn: [], existing: existing, allowNew: true).primary == .existing("Ideas"))
    }

    @Test func createsANewCategoryOnlyWhenAllowed() {
        #expect(SortingRules.decide(category: "Travel", alsoIn: [], existing: existing, allowNew: true).primary == .new("Travel"))
        #expect(SortingRules.decide(category: "Travel", alsoIn: [], existing: existing, allowNew: false).primary == .inbox)
    }

    @Test func namesAreOneOrTwoWordsInTitleCase() {
        #expect(SortingRules.normalizedName("home improvement projects") == "Home Improvement")
        #expect(SortingRules.normalizedName("  travel   plans ") == "Travel Plans")
        #expect(SortingRules.normalizedName("\"Health\".") == "Health")
        #expect(SortingRules.normalizedName("DIY") == "DIY")
        #expect(SortingRules.normalizedName("Kids & School") == "Kids & School")
        #expect(SortingRules.normalizedName("home & garden projects") == "Home & Garden")
        #expect(SortingRules.normalizedName("& Travel &") == "Travel")
    }

    @Test func placeholderNamesLeaveTheNoteInInbox() {
        for name in ["Inbox", "notes", "Misc", "Other", "General", "To Do", "Reminders", "", "  ", "123"] {
            #expect(SortingRules.decide(category: name, alsoIn: ["Work"], existing: existing, allowNew: true) == .init(primary: .inbox, secondary: []), "\(name)")
        }
    }

    @Test func secondaryCategoriesMustAlreadyExist() {
        let decision = SortingRules.decide(category: "Travel", alsoIn: ["Shopping", "Photography", "Money", "Work"], existing: existing, allowNew: true)
        #expect(decision.primary == .new("Travel"))
        #expect(decision.secondary == ["Shopping", "Money"])
    }

    @Test func secondaryNeverRepeatsThePrimaryOrItself() {
        let decision = SortingRules.decide(category: "Work", alsoIn: ["work", "Ideas", "ideas"], existing: existing, allowNew: true)
        #expect(decision.secondary == ["Ideas"])
    }

    @Test func secondariesNeedSupportFromTheNotesAlreadyThere() {
        let confirmed = SortingRules.confirmSecondaries(["Shopping", "Money"], scores: ["Shopping": 0.45, "Money": 0.2], threshold: 0.4)
        #expect(confirmed == ["Shopping"])
    }
}

struct SortingPromptTests {
    @Test func saysWhenThereAreNoCategoriesYet() {
        #expect(SortingPrompt.prompt(note: "x", categories: [], examples: []).contains("Existing categories: none yet"))
    }

    @Test func listsCategoriesByNameOnly() {
        // Sample notes under each name confused the model badly in testing (3 of 9 right, against 8).
        let prompt = SortingPrompt.prompt(note: "x", categories: ["trip", "app"], examples: [])
        #expect(prompt.contains("Existing categories: trip, app"))
    }

    @Test func includesExamplesOnlyWhenThereAreSome() {
        let none = SortingPrompt.prompt(note: "x", categories: [], examples: [])
        #expect(!none.contains("filed similar notes"))
        let example = SortingExample(noteID: UUID(), text: "Buy a tripod", category: "Shopping")
        let some = SortingPrompt.prompt(note: "x", categories: [], examples: [example])
        #expect(some.contains("\"Buy a tripod\" → Shopping"))
    }

    @Test func theClarityCheckSeesTheNoteWithoutTheRealCategories() {
        let prompt = SortingPrompt.clarityPrompt(note: "Pay the electricity bill")
        #expect(prompt.contains("Pay the electricity bill"))
        #expect(prompt.contains("none yet"))
    }

    @Test func longNotesAreClippedToStayWithinTheContextWindow() {
        let long = String(repeating: "word ", count: 2_000)
        let prompt = SortingPrompt.prompt(note: long, categories: [], examples: [])
        #expect(prompt.count < SortingPrompt.maximumNoteLength + 100)
    }
}

/// Short, messy notes like real captures, with four personal-style categories (short, lowercase names).
enum SortingFixtures {
    static let categories = ["studio", "app", "trip", "Learning"]

    /// Fragments the model must never see.
    static let fragments = ["anyway", "Well, this could be."]

    /// Need the real model's judgement; checked through the debug evaluation hook.
    static let unclear = [
        "That's on the other side, right? Okay, I know personally, I never said.",
        "Just keep it level and intermittent, serious. So you spoke",
    ]

    static let filable = [
        "Prepare the stage setup marketing",
        "Work on the orbit application.lumen",
        "Work on the Starling game.",
    ]

    /// Clear notes that must still be sorted, into existing or new categories.
    static let clear = [
        "Book the train tickets.",
        "Fix the crash in the application.",
        "Send the request to Maya for the visa approval.",
        "Learn about Vim macros.",
        "Call mum about Sunday lunch",
        "Pay the electricity bill",
        "Dentist appointment on Thursday at 4",
        "Buy a tripod before the trip to Lisbon",
        "Pick up milk, eggs and coffee beans",
        "Renew the car insurance before the 20th",
        "Try the new running route along the canal tomorrow morning",
        "Podcast idea: interviews with people who changed careers after 40",
        "Book the events on Tripnest.",
        "Order more printer paper for the office",
    ]
}

struct SortingGateTests {
    @Test func fragmentsNeverReachTheModel() {
        for text in SortingFixtures.fragments + ["qwe", "test 2", "eee", "", "   "] {
            #expect(!SortingGate.allowsSorting(text), "\(text)")
        }
    }

    @Test func everyRealNoteGetsPastTheGate() {
        for text in SortingFixtures.unclear + SortingFixtures.filable + SortingFixtures.clear {
            #expect(SortingGate.allowsSorting(text), "\(text)")
        }
    }

    @Test func wordsMustBeRealWordsToCount() {
        #expect(SortingGate.wordCount("Well, this could be.") == 4)
        #expect(SortingGate.wordCount("Dentist appointment on Thursday at 4") == 6)
        #expect(SortingGate.wordCount("— … !") == 0)
    }
}

struct SortingFitTests {
    let scores = ["studio": 0.1, "app": 0.5, "trip": 0.2, "Learning": 0.05]

    @Test func noFitLeavesTheNoteInInbox() {
        let decision = SortingRules.decide(fit: .none, category: "Learning", alsoIn: ["app"], existing: SortingFixtures.categories, allowNew: true, scores: scores, weakFloor: 0.35)
        #expect(decision == .init(primary: .inbox, secondary: []))
    }

    @Test func aWeakFitNeedsTheCategorysNotesToAgree() {
        let unsupported = SortingRules.decide(fit: .weak, category: "Learning", alsoIn: [], existing: SortingFixtures.categories, allowNew: true, scores: scores, weakFloor: 0.35)
        #expect(unsupported.primary == .inbox)
        let supported = SortingRules.decide(fit: .weak, category: "app", alsoIn: [], existing: SortingFixtures.categories, allowNew: true, scores: scores, weakFloor: 0.35)
        #expect(supported.primary == .existing("app"))
    }

    @Test func aWeakFitNeverCreatesACategory() {
        let decision = SortingRules.decide(fit: .weak, category: "Gardening", alsoIn: [], existing: SortingFixtures.categories, allowNew: true, scores: scores, weakFloor: 0.35)
        #expect(decision.primary == .inbox)
    }

    @Test func aClearFitCreatesNewCategoriesAndJoinsUnlikeOnes() {
        let new = SortingRules.decide(fit: .clear, category: "Money", alsoIn: [], existing: SortingFixtures.categories, allowNew: true, scores: scores, weakFloor: 0.35)
        #expect(new.primary == .new("Money"))
        // Learning's notes look nothing like this one (score 0.05), but the model is sure.
        let unlike = SortingRules.decide(fit: .clear, category: "learning", alsoIn: [], existing: SortingFixtures.categories, allowNew: true, scores: scores, weakFloor: 0.35)
        #expect(unlike.primary == .existing("Learning"))
    }

    @Test func aNewNameGivesWayToAnExistingCategoryWhoseNotesMatch() {
        // The model says "Travel", but the notes already in "trip" match this one strongly.
        let tripScores = ["studio": 0.1, "app": 0.12, "trip": 0.52, "Learning": 0.05]
        let decision = SortingRules.decide(fit: .clear, category: "Travel", alsoIn: [], existing: SortingFixtures.categories, allowNew: true, scores: tripScores, evidence: ["trip"], weakFloor: 0.35, reuseFloor: 0.4)
        #expect(decision.primary == .existing("trip"))
    }

    @Test func aHighScoreWithoutASharedWordIsNotEnoughToReuse() {
        // "Dentist appointment on Thursday" scored 0.29 against Family on sentence shape alone.
        let decision = SortingRules.decide(fit: .clear, category: "Health", alsoIn: [], existing: ["Family"], allowNew: true, scores: ["Family": 0.45], evidence: [], weakFloor: 0.25, reuseFloor: 0.3)
        #expect(decision.primary == .new("Health"))
    }

    @Test func aNewNameStandsWhenNoExistingCategoryMatches() {
        let decision = SortingRules.decide(fit: .clear, category: "Money", alsoIn: [], existing: SortingFixtures.categories, allowNew: true, scores: scores, weakFloor: 0.35, reuseFloor: 0.6)
        #expect(decision.primary == .new("Money"))
    }

    @Test func aWeakNewNameOnlyLandsInAStronglyMatchingCategory() {
        let tripScores = ["trip": 0.52]
        let matched = SortingRules.decide(fit: .weak, category: "Travel", alsoIn: [], existing: SortingFixtures.categories, allowNew: true, scores: tripScores, evidence: ["trip"], weakFloor: 0.35, reuseFloor: 0.4)
        #expect(matched.primary == .existing("trip"))
        let unmatched = SortingRules.decide(fit: .weak, category: "Travel", alsoIn: [], existing: SortingFixtures.categories, allowNew: true, scores: ["trip": 0.2], evidence: ["trip"], weakFloor: 0.35, reuseFloor: 0.4)
        #expect(unmatched.primary == .inbox)
    }

    @Test func strongEvidenceOverridesAnExistingCategoryWithNone() {
        // "Work on the Starling game." — the model said Learning, whose notes are nothing like it,
        // while app's notes share "game".
        let gameScores = ["studio": 0.05, "app": 0.48, "trip": 0.02, "Learning": 0.03]
        let decision = SortingRules.decide(fit: .clear, category: "Learning", alsoIn: [], existing: SortingFixtures.categories, allowNew: true, scores: gameScores, evidence: ["app"], weakFloor: 0.35, reuseFloor: 0.4)
        #expect(decision.primary == .existing("app"))
        let withoutSharedWord = SortingRules.decide(fit: .clear, category: "Learning", alsoIn: [], existing: SortingFixtures.categories, allowNew: true, scores: gameScores, evidence: [], weakFloor: 0.35, reuseFloor: 0.4)
        #expect(withoutSharedWord.primary == .existing("Learning"))
    }

    @Test func theModelsChoiceStandsWithoutStrongEvidenceAgainstIt() {
        // Learning's notes are unlike this one, but nothing else matches strongly either.
        let decision = SortingRules.decide(fit: .clear, category: "Learning", alsoIn: [], existing: SortingFixtures.categories, allowNew: true, scores: ["app": 0.3, "Learning": 0.02], weakFloor: 0.35, reuseFloor: 0.4)
        #expect(decision.primary == .existing("Learning"))
    }

    @Test func unknownFitWordsAreTreatedAsWeak() {
        #expect(SortingFit(modelAnswer: "clear") == .clear)
        #expect(SortingFit(modelAnswer: " None ") == SortingFit.none)
        #expect(SortingFit(modelAnswer: "maybe") == .weak)
    }
}
