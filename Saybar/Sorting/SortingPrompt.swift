import Foundation

/// A note the user filed by hand, shown to the model as an example of how they sort.
nonisolated struct SortingExample: Equatable, Sendable {
    let noteID: UUID
    let text: String
    let category: String
}

/// What the on-device model is told. Kept small: the context window is about 8,000 tokens, so
/// it gets the category names and a few examples, never the whole note store.
nonisolated enum SortingPrompt {
    static let maximumNoteLength = 1_500
    static let maximumExampleLength = 120

    private static let areas = """
    A category is the area of life a note belongs to. Typical areas: Work (job, colleagues, \
    meetings), Home (house, chores, repairs), Family, Friends, Health (doctors, medicine), \
    Fitness (exercise, sport), Money (bills, insurance, payments), Shopping (things to buy), \
    Travel (trips, bookings), Ideas (ideas for projects, products, apps or stories), \
    Learning (courses, books, study).
    """

    private static let naming = """
    A category name is one or two words in Title Case. Never use Inbox, Notes, Misc, Other, \
    General, Reminders or To Do.
    """

    /// For choosing the category, plus the person's own names.
    static let instructions = """
    You sort short personal notes into categories, like a person filing paper into folders.
    \(areas)
    Use an existing category when the note is clearly about that area. The person's own category \
    names may be short, lowercase or personal. Never create a category that means the same as an \
    existing one. If none fits well, create a better one rather than forcing it.
    \(naming)
    Only list other categories when the note is truly about two areas at once; usually list none.
    """

    /// For the clarity check: the same task, with leaving a note unsorted as a proper answer.
    static let clarityInstructions = """
    You sort short personal notes into categories, like a person filing paper into folders.
    \(areas)
    First judge the note. A fragment, an unfinished sentence, or a remark about nothing in \
    particular has no fit: leave it unsorted. If you can only guess, the fit is weak. Leaving a \
    note unsorted is correct when it is unclear; the person will file it themselves.
    When the fit is clear, use an existing category if the note is clearly about that area. If it \
    clearly belongs to an area that has no category yet, name a new one.
    \(naming)
    """

    /// The clarity check judges the note on its own, as if nothing had been filed yet.
    static func clarityPrompt(note: String) -> String {
        "Existing categories: none yet\n\nNote: " + clip(note, to: maximumNoteLength)
    }

    static func prompt(note: String, categories: [String], examples: [SortingExample]) -> String {
        var parts: [String] = []
        parts.append("Existing categories: " + (categories.isEmpty ? "none yet" : categories.joined(separator: ", ")))
        if !examples.isEmpty {
            let lines = examples.map { "- \"\(clip($0.text, to: maximumExampleLength))\" → \($0.category)" }
            parts.append("How this person filed similar notes themselves. Use the same category only for the same kind of note:\n" + lines.joined(separator: "\n"))
        }
        parts.append("Note: " + clip(note, to: maximumNoteLength))
        return parts.joined(separator: "\n\n")
    }

    private static func clip(_ text: String, to length: Int) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        return flat.count > length ? String(flat.prefix(length)) + "…" : flat
    }
}
