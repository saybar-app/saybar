import FoundationModels

/// Sorts a note with Apple's on-device language model. Each note gets a fresh session, so
/// one note's answer never leaks into the next.
final class FoundationModelSorter {
    private var warmSession: LanguageModelSession?

    var isAvailable: Bool {
        SystemLanguageModel.default.isAvailable
    }

    /// Loads the model ahead of time, for example while the user is still speaking. The clarity
    /// check runs first, so that is the session made ready.
    func prewarm() {
        guard isAvailable, warmSession == nil else { return }
        let session = LanguageModelSession(instructions: SortingPrompt.clarityInstructions)
        session.prewarm()
        warmSession = session
    }

    /// How clearly the note belongs anywhere, judged without the real categories in view.
    func clarity(of note: String) async throws -> SortingFit {
        let session = warmSession ?? LanguageModelSession(instructions: SortingPrompt.clarityInstructions)
        warmSession = nil
        let response = try await session.respond(to: SortingPrompt.clarityPrompt(note: note), generating: ClarityResponse.self, options: GenerationOptions(sampling: .greedy)).content
        return SortingFit(modelAnswer: response.fit)
    }

    func sort(note: String, categories: [String], examples: [SortingExample]) async throws -> SortingResponse {
        let session = LanguageModelSession(instructions: SortingPrompt.instructions)
        let prompt = SortingPrompt.prompt(note: note, categories: categories, examples: examples)
        return try await session.respond(to: prompt, generating: SortingResponse.self, options: GenerationOptions(sampling: .greedy)).content
    }
}
