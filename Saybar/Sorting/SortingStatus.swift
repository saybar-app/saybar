import Foundation
import FoundationModels

/// Which way notes are being sorted, and the one calm line Settings shows about it.
enum SortingStatus {
    case appleIntelligence
    case similarity(SystemLanguageModel.Availability.UnavailableReason?)

    static var current: SortingStatus {
        if Tuning.forceSimilaritySorting { return .similarity(nil) }
        switch SystemLanguageModel.default.availability {
        case .available: return .appleIntelligence
        case .unavailable(let reason): return .similarity(reason)
        }
    }

    var usesAppleIntelligence: Bool {
        if case .appleIntelligence = self { true } else { false }
    }

    var message: String {
        switch self {
        case .appleIntelligence:
            Strings.Sorting.appleIntelligence
        case .similarity(.appleIntelligenceNotEnabled):
            Strings.Sorting.appleIntelligenceOff
        case .similarity(.modelNotReady):
            Strings.Sorting.modelNotReady
        case .similarity(.deviceNotEligible):
            Strings.Sorting.deviceNotEligible
        case .similarity:
            Strings.Sorting.similarity
        }
    }
}

/// Hidden settings for tuning, set with `defaults write`. Not shown in the interface.
enum Tuning {
    static var linkThreshold: Double {
        UserDefaults.standard.object(forKey: "linkThreshold") as? Double ?? LinkRules.defaultThreshold
    }

    static var similaritySortThreshold: Double {
        UserDefaults.standard.object(forKey: "similaritySortThreshold") as? Double ?? SimilaritySorter.defaultThreshold
    }

    /// The model's extra categories must score at least this against the notes already there.
    static var secondaryThreshold: Double {
        UserDefaults.standard.object(forKey: "secondaryThreshold") as? Double ?? 0.35
    }

    /// A note the model is unsure about joins an existing category only if it is at least this
    /// similar to that category's notes.
    static var weakFitFloor: Double {
        UserDefaults.standard.object(forKey: "weakFitFloor") as? Double ?? 0.25
    }

    /// The model's new category name gives way to an existing category whose notes match the
    /// note at least this well and share a distinctive word with it.
    static var reuseFloor: Double {
        UserDefaults.standard.object(forKey: "reuseFloor") as? Double ?? 0.30
    }

    /// A past correction is shown to the model only if it is at least this similar to the new note.
    static var exampleThreshold: Double {
        UserDefaults.standard.object(forKey: "exampleThreshold") as? Double ?? 0.25
    }

    static var forceSimilaritySorting: Bool {
        UserDefaults.standard.bool(forKey: "forceSimilaritySorting")
    }
}
