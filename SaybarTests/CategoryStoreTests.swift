import Foundation
import Testing
@testable import Saybar

struct CategoryStoreTests {
    let store: NoteStore

    init() throws {
        store = try NoteStore.inMemory()
    }

    @Test func duplicateNamesIgnoreCaseAndReturnTheExistingCategory() throws {
        let first = try store.createCategory(named: "Shopping", createdBy: .ai)
        let second = try store.createCategory(named: "  shopping ", createdBy: .user)
        #expect(first.id == second.id)
        #expect(try store.categories().count == 1)
    }

    @Test func emptyNameIsRejected() throws {
        #expect(throws: EmptyCategoryNameError.self) {
            try store.createCategory(named: "   ", createdBy: .user)
        }
    }

    @Test func coloursAreAssignedInOrderAndReused() throws {
        var slots: [Int] = []
        for index in 0..<10 {
            slots.append(try store.createCategory(named: "Category \(index)", createdBy: .ai).colorIndex)
        }
        #expect(slots == [0, 1, 2, 3, 4, 5, 6, 7, 0, 1])
    }

    @Test func freedColourIsReusedFirst() throws {
        for index in 0..<8 {
            try store.createCategory(named: "Category \(index)", createdBy: .ai)
        }
        try store.db.run("DELETE FROM category WHERE color_index = 3")
        #expect(try store.createCategory(named: "Fresh", createdBy: .user).colorIndex == 3)
    }

    @Test func sortingFilesPrimaryAndUpToTwoSecondaries() throws {
        let note = try store.createNote(text: "Plan a trip to Lisbon", source: .typed)
        let travel = try store.createCategory(named: "Travel", createdBy: .ai)
        let ideas = try store.createCategory(named: "Ideas", createdBy: .ai)
        let money = try store.createCategory(named: "Money", createdBy: .ai)
        let family = try store.createCategory(named: "Family", createdBy: .ai)
        let applied = try store.applySorting(noteID: note.id, primary: travel.id, secondary: [ideas.id, travel.id, money.id, family.id])
        #expect(applied)
        #expect(try store.primaryCategory(of: note.id)?.id == travel.id)
        let assignments = try store.assignments(for: note.id)
        #expect(assignments.count == 3)
        #expect(assignments.filter(\.isPrimary).count == 1)
        #expect(assignments.allSatisfy { $0.origin == .ai })
        #expect(Set(assignments.map(\.categoryID)) == [travel.id, ideas.id, money.id])
    }

    @Test func resortingReplacesEarlierModelResult() throws {
        let note = try store.createNote(text: "note", source: .typed)
        let a = try store.createCategory(named: "A", createdBy: .ai)
        let b = try store.createCategory(named: "B", createdBy: .ai)
        try store.applySorting(noteID: note.id, primary: a.id, secondary: [])
        try store.applySorting(noteID: note.id, primary: b.id, secondary: [])
        #expect(try store.primaryCategory(of: note.id)?.id == b.id)
        #expect(try store.assignments(for: note.id).count == 1)
    }

    @Test func refilingRecordsACorrectionAndMarksTheUserDecision() throws {
        let note = try store.createNote(text: "Buy a tripod", source: .typed)
        let ideas = try store.createCategory(named: "Ideas", createdBy: .ai)
        let shopping = try store.createCategory(named: "Shopping", createdBy: .user)
        try store.applySorting(noteID: note.id, primary: ideas.id, secondary: [])
        #expect(try !store.hasUserDecision(for: note.id))

        try store.refile(noteID: note.id, to: shopping.id)

        let primary = try #require(try store.assignments(for: note.id).first { $0.isPrimary })
        #expect(primary.categoryID == shopping.id)
        #expect(primary.origin == .user)
        let correction = try #require(try store.recentCorrections().first)
        #expect(correction.noteID == note.id)
        #expect(correction.fromCategoryID == ideas.id)
        #expect(correction.toCategoryID == shopping.id)
        #expect(try store.hasUserDecision(for: note.id))
    }

    @Test func modelNeverOverwritesAUserDecision() throws {
        let note = try store.createNote(text: "Buy a tripod", source: .typed)
        let shopping = try store.createCategory(named: "Shopping", createdBy: .user)
        let ideas = try store.createCategory(named: "Ideas", createdBy: .ai)
        try store.refile(noteID: note.id, to: shopping.id)

        let applied = try store.applySorting(noteID: note.id, primary: ideas.id, secondary: [])

        #expect(!applied)
        #expect(try store.primaryCategory(of: note.id)?.id == shopping.id)
    }

    @Test func movingBackToInboxIsAlsoAUserDecision() throws {
        let note = try store.createNote(text: "keep unsorted", source: .typed)
        let ideas = try store.createCategory(named: "Ideas", createdBy: .ai)
        try store.applySorting(noteID: note.id, primary: ideas.id, secondary: [])
        try store.refile(noteID: note.id, to: nil)

        #expect(try store.primaryCategory(of: note.id) == nil)
        #expect(try store.recentCorrections().first?.toCategoryID == nil)
        #expect(try !store.applySorting(noteID: note.id, primary: ideas.id, secondary: []))
        #expect(try store.primaryCategory(of: note.id) == nil)
    }

    @Test func refilingToASecondaryPromotesIt() throws {
        let note = try store.createNote(text: "note", source: .typed)
        let a = try store.createCategory(named: "A", createdBy: .ai)
        let b = try store.createCategory(named: "B", createdBy: .ai)
        try store.applySorting(noteID: note.id, primary: a.id, secondary: [b.id])
        try store.refile(noteID: note.id, to: b.id)
        let assignments = try store.assignments(for: note.id)
        #expect(assignments.count == 1)
        #expect(assignments.first?.categoryID == b.id)
        #expect(assignments.first?.isPrimary == true)
    }

    @Test func refilingToTheSameCategoryDoesNothing() throws {
        let note = try store.createNote(text: "note", source: .typed)
        let a = try store.createCategory(named: "A", createdBy: .user)
        try store.refile(noteID: note.id, to: a.id)
        try store.refile(noteID: note.id, to: a.id)
        #expect(try store.recentCorrections().count == 1)
    }

    @Test func recentCorrectionsAreNewestFirstAndCapped() throws {
        let categories = try (0..<3).map { try store.createCategory(named: "C\($0)", createdBy: .user) }
        let base = Date(timeIntervalSince1970: 1_000)
        for index in 0..<12 {
            let note = try store.createNote(text: "n\(index)", source: .typed)
            try store.refile(noteID: note.id, to: categories[index % 3].id, at: base.addingTimeInterval(Double(index)))
        }
        let recent = try store.recentCorrections()
        #expect(recent.count == 10)
        #expect(recent.first?.createdAt == base.addingTimeInterval(11))
    }
}
