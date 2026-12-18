import Foundation
import Testing
@testable import Saybar

struct CategoryManagementTests {
    let store: NoteStore

    init() throws {
        store = try NoteStore.inMemory()
    }

    @Test func renameKeepsNotesAndHistory() throws {
        let note = try store.createNote(text: "Flights", source: .typed)
        let trips = try store.createCategory(named: "Trips", createdBy: .ai)
        try store.refile(noteID: note.id, to: trips.id)
        try store.renameCategory(trips.id, to: "Travel")
        #expect(try store.primaryCategory(of: note.id)?.name == "Travel")
        #expect(try store.recentCorrections().first?.toCategoryID == trips.id)
    }

    @Test func renameToAnotherCategorysNameIsRefused() throws {
        let travel = try store.createCategory(named: "Travel", createdBy: .ai)
        let trips = try store.createCategory(named: "Trips", createdBy: .ai)
        #expect(throws: CategoryNameTakenError.self) {
            try store.renameCategory(trips.id, to: "travel")
        }
        try store.renameCategory(travel.id, to: "TRAVEL")
        #expect(try store.category(id: travel.id)?.name == "TRAVEL")
    }

    @Test func recolourChangesTheSlot() throws {
        let work = try store.createCategory(named: "Work", createdBy: .user)
        try store.setColor(5, forCategory: work.id)
        #expect(try store.category(id: work.id)?.colorIndex == 5)
    }

    @Test func mergeMovesNotesAndCorrections() throws {
        let trips = try store.createCategory(named: "Trips", createdBy: .ai)
        let travel = try store.createCategory(named: "Travel", createdBy: .ai)
        let flights = try store.createNote(text: "Flights", source: .typed)
        try store.refile(noteID: flights.id, to: trips.id)

        try store.mergeCategory(trips.id, into: travel.id)

        #expect(try store.category(id: trips.id) == nil)
        #expect(try store.primaryCategory(of: flights.id)?.id == travel.id)
        #expect(try store.recentCorrections().first?.toCategoryID == travel.id)
    }

    @Test func mergeOfANoteFiledUnderBothKeepsOneAndPromotesTheTarget() throws {
        let trips = try store.createCategory(named: "Trips", createdBy: .ai)
        let travel = try store.createCategory(named: "Travel", createdBy: .ai)
        let note = try store.createNote(text: "Hotels", source: .typed)
        try store.applySorting(noteID: note.id, primary: trips.id, secondary: [travel.id])

        try store.mergeCategory(trips.id, into: travel.id)

        let assignments = try store.assignments(for: note.id)
        #expect(assignments.count == 1)
        #expect(assignments.first?.categoryID == travel.id)
        #expect(assignments.first?.isPrimary == true)
    }

    @Test func deletingACategorySendsItsNotesToInbox() throws {
        let work = try store.createCategory(named: "Work", createdBy: .ai)
        let note = try store.createNote(text: "Report", source: .typed)
        try store.refile(noteID: note.id, to: work.id)
        try store.deleteCategory(work.id)
        #expect(try store.primaryCategory(of: note.id) == nil)
        #expect(try store.note(id: note.id) != nil)
        #expect(try store.recentCorrections().first?.toCategoryID == nil)
    }

    @Test func addingACategoryToAnInboxNoteFilesIt() throws {
        let note = try store.createNote(text: "Milk", source: .typed)
        let shopping = try store.createCategory(named: "Shopping", createdBy: .user)
        try store.addCategory(shopping.id, toNote: note.id)
        #expect(try store.primaryCategory(of: note.id)?.id == shopping.id)
        #expect(try store.hasUserDecision(for: note.id))
    }

    @Test func addingASecondCategoryKeepsThePrimary() throws {
        let note = try store.createNote(text: "Tripod", source: .typed)
        let shopping = try store.createCategory(named: "Shopping", createdBy: .user)
        let travel = try store.createCategory(named: "Travel", createdBy: .user)
        try store.addCategory(shopping.id, toNote: note.id)
        try store.addCategory(travel.id, toNote: note.id)
        let assignments = try store.assignments(for: note.id)
        #expect(assignments.count == 2)
        #expect(assignments.first { $0.isPrimary }?.categoryID == shopping.id)
        #expect(assignments.allSatisfy { $0.origin == .user })
    }

    @Test func removingThePrimaryPromotesTheNextAndRecordsACorrection() throws {
        let note = try store.createNote(text: "Tripod", source: .typed)
        let shopping = try store.createCategory(named: "Shopping", createdBy: .ai)
        let travel = try store.createCategory(named: "Travel", createdBy: .ai)
        try store.applySorting(noteID: note.id, primary: shopping.id, secondary: [travel.id])

        try store.removeCategory(shopping.id, fromNote: note.id)

        #expect(try store.primaryCategory(of: note.id)?.id == travel.id)
        let correction = try #require(try store.recentCorrections().first)
        #expect(correction.fromCategoryID == shopping.id)
        #expect(correction.toCategoryID == travel.id)
    }

    @Test func removingTheOnlyCategorySendsTheNoteToInbox() throws {
        let note = try store.createNote(text: "Milk", source: .typed)
        let shopping = try store.createCategory(named: "Shopping", createdBy: .ai)
        try store.applySorting(noteID: note.id, primary: shopping.id, secondary: [])
        try store.removeCategory(shopping.id, fromNote: note.id)
        #expect(try store.primaryCategory(of: note.id) == nil)
        #expect(try store.hasUserDecision(for: note.id))
    }

    @Test func removingASecondaryLeavesThePrimaryAlone() throws {
        let note = try store.createNote(text: "Tripod", source: .typed)
        let shopping = try store.createCategory(named: "Shopping", createdBy: .ai)
        let travel = try store.createCategory(named: "Travel", createdBy: .ai)
        try store.applySorting(noteID: note.id, primary: shopping.id, secondary: [travel.id])
        try store.removeCategory(travel.id, fromNote: note.id)
        #expect(try store.assignments(for: note.id).map(\.categoryID) == [shopping.id])
        #expect(try store.recentCorrections().isEmpty)
    }

    @Test func activeLinksLeaveOutDismissedOnes() throws {
        let a = try store.createNote(text: "a", source: .typed)
        let b = try store.createNote(text: "b", source: .typed)
        let c = try store.createNote(text: "c", source: .typed)
        try store.suggestLink(between: a.id, and: b.id, score: 0.5)
        try store.suggestLink(between: a.id, and: c.id, score: 0.5)
        try store.removeLink(a.id, c.id)
        #expect(try store.activeLinks().count == 1)
    }
}
