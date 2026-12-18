import Foundation
import Testing
@testable import Saybar

/// The one-off review: notes the AI filed under older rules are checked once again.
/// Fragments and notes the model now calls unclear go back to Inbox; nothing else moves.
struct FilingReviewTests {
    let store: NoteStore
    let app: Saybar.Category
    let learning: Saybar.Category

    init() throws {
        store = try NoteStore.inMemory()
        app = try store.createCategory(named: "app", createdBy: .user)
        learning = try store.createCategory(named: "Learning", createdBy: .ai)
    }

    func filed(_ text: String, in category: Saybar.Category, by origin: Origin = .ai) throws -> Note {
        let note = try store.createNote(text: text, source: .voice)
        if origin == .ai {
            try store.applySorting(noteID: note.id, primary: category.id, secondary: [])
        } else {
            try store.refile(noteID: note.id, to: category.id)
        }
        return note
    }

    @Test func onlyNotesTheAIFiledAndNobodyTouchedAreReviewed() throws {
        let aiFiled = try filed("Work on the orbit application.lumen", in: app)
        _ = try filed("Work on the maze game.", in: app, by: .user)
        _ = try store.createNote(text: "qwe", source: .typed)
        let deleted = try filed("Learn about Vim macros.", in: learning)
        try store.moveToRecentlyDeleted(deleted.id)
        let secondaryByUser = try filed("Book the respective places on Tripnest.", in: learning)
        try store.addCategory(app.id, toNote: secondaryByUser.id)

        #expect(try store.aiFiledNotesWithoutUserDecision().map(\.id) == [aiFiled.id])
    }

    @Test func clearingAIFilingSendsTheNoteToInboxButNeverOverridesTheUser() throws {
        let aiFiled = try filed("anyway", in: learning)
        let userFiled = try filed("Work on the maze game.", in: app, by: .user)
        #expect(try store.clearAISorting(aiFiled.id))
        #expect(try store.primaryCategory(of: aiFiled.id) == nil)
        #expect(try !store.clearAISorting(userFiled.id))
        #expect(try store.primaryCategory(of: userFiled.id)?.id == app.id)
    }

    @Test func fragmentsAndUnclearNotesGoBackToInboxAndClearOnesStay() async throws {
        let fragment = try filed("anyway", in: learning)
        let remark = try filed("Well, this could be.", in: app)
        let junk = try filed("Just keep it level and intermittent, serious. So you spoke", in: learning)
        let unsure = try filed("That's on the other side, right? Okay, I know personally, I never said.", in: learning)
        let clear = try filed("Work on the Starling game.", in: app)
        let userFiled = try filed("anyway too", in: app, by: .user)
        let processor = NoteProcessor(store: store)
        await processor.backfillFeatures()

        let verdicts: [String: SortingFit] = [
            "Just keep it level and intermittent, serious. So you spoke": .none,
            "That's on the other side, right? Okay, I know personally, I never said.": .weak,
            "Work on the Starling game.": .clear,
        ]
        let moved = await processor.reviewAIFiling(clarity: { verdicts[$0] })

        #expect(Set(moved) == [fragment.id, remark.id, junk.id, unsure.id])
        for note in [fragment, remark, junk, unsure] {
            #expect(try store.primaryCategory(of: note.id) == nil, "\(note.text)")
        }
        #expect(try store.primaryCategory(of: clear.id)?.id == app.id)
        #expect(try store.primaryCategory(of: userFiled.id)?.id == app.id)
    }

    @Test func withoutTheModelOnlyFragmentsMove() async throws {
        let fragment = try filed("anyway", in: learning)
        let junk = try filed("Just keep it level and intermittent, serious. So you spoke", in: learning)
        let processor = NoteProcessor(store: store)
        await processor.backfillFeatures()

        let moved = await processor.reviewAIFiling(clarity: { _ in nil })

        #expect(moved == [fragment.id])
        #expect(try store.primaryCategory(of: junk.id)?.id == learning.id)
    }
}
