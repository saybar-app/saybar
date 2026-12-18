import FoundationModels

/// What Apple's on-device model returns for a note, through guided generation.
/// Properties are generated in order, so naming the topic first steadies the category choice.
/// Whether a category is new is worked out by the app, not trusted to the model.
@Generable
nonisolated struct SortingResponse: Equatable {
    @Guide(description: "What the note is about, in three to six words.")
    var topic: String

    @Guide(description: "The category to file the note in: an existing category if the note is clearly about that area, otherwise a new one- or two-word name in Title Case.")
    var category: String

    @Guide(description: "Other existing categories the note is just as clearly about. Usually empty.", .maximumCount(2))
    var alsoIn: [String]
}

/// The clarity check: the model sorts the note as if there were no categories
/// yet, and only its judgement of fit is kept. Measured on 54 notes, this framing told junk from
/// real notes far better than asking alongside the real categories, where "no category matches"
/// and "this isn't a note" blur together.
@Generable
nonisolated struct ClarityResponse: Equatable {
    @Guide(description: "What the note is about, in three to six words.")
    var topic: String

    @Guide(
        description: "How clearly the note belongs to one area of life. clear: it obviously does. weak: you can only guess. none: a fragment, an unfinished sentence, or a remark about nothing in particular.",
        .anyOf(["clear", "weak", "none"])
    )
    var fit: String

    @Guide(description: "The category to file the note in: an existing category if the note is clearly about that area, otherwise a new one- or two-word name in Title Case.")
    var category: String
}
