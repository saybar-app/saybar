import Foundation
import Testing
@testable import Saybar

struct DaySectionsTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    let now = Date(timeIntervalSince1970: 1_796_050_800) // 15:00 UTC on a fixed day

    func note(_ hoursAgo: Double) -> Note {
        let date = now.addingTimeInterval(-hoursAgo * 3_600)
        return Note(id: UUID(), text: "\(hoursAgo)", createdAt: date, updatedAt: date, source: .typed, embedding: nil, keywords: nil, deletedAt: nil)
    }

    @Test func groupsByDayKeepingNewestFirst() {
        let notes = [note(1), note(2), note(30), note(31), note(24 * 10)]
        let sections = DaySections.group(notes, now: now, calendar: calendar)
        #expect(sections.map(\.notes.count) == [2, 2, 1])
        #expect(sections[0].title == Strings.Notes.today)
        #expect(sections[1].title == Strings.Notes.yesterday)
        #expect(sections[0].notes.map(\.text) == ["1.0", "2.0"])
    }

    @Test func recentDaysUseTheWeekdayAndOlderDaysTheDate() {
        let threeDaysAgo = now.addingTimeInterval(-3 * 86_400)
        let weekday = DaySections.title(for: threeDaysAgo, now: now, calendar: calendar)
        #expect(weekday != Strings.Notes.today && weekday != Strings.Notes.yesterday)
        let weekdayHasDigits = weekday.contains { $0.isNumber }
        #expect(!weekdayHasDigits)
        let older = DaySections.title(for: now.addingTimeInterval(-20 * 86_400), now: now, calendar: calendar)
        let olderHasDigits = older.contains { $0.isNumber }
        #expect(olderHasDigits)
    }

    @Test func emptyInputGivesNoSections() {
        #expect(DaySections.group([], now: now, calendar: calendar).isEmpty)
    }
}

struct NoteSearchTests {
    @Test func everyWordMustAppearIgnoringCaseAndAccents() {
        #expect(NoteSearch.matches("Book flights to Lisbon for March", query: "lisbon march"))
        #expect(!NoteSearch.matches("Book flights to Lisbon", query: "lisbon hotel"))
        #expect(NoteSearch.matches("Café on Rua Augusta", query: "cafe"))
        #expect(NoteSearch.matches("anything", query: "   "))
    }
}

struct RelationReasonTests {
    let link = Link(noteAID: UUID(), noteBID: UUID(), origin: .ai, score: 0.4, status: .suggested)

    @Test func namesSharedWordsAsTheNoteWritesThem() {
        let reason = RelationReason.text(for: link, sharedKeywords: ["lisbon"], otherNoteText: "Hotels in Lisbon")
        #expect(reason == Strings.Notes.bothMention("Lisbon"))
    }

    @Test func fallsBackToSimilarWording() {
        #expect(RelationReason.text(for: link, sharedKeywords: [], otherNoteText: "x") == Strings.Notes.similarWording)
    }

    @Test func userLinksSaySo() {
        var confirmed = link
        confirmed.status = .confirmed
        #expect(RelationReason.text(for: confirmed, sharedKeywords: ["lisbon"], otherNoteText: "Lisbon") == Strings.Notes.linkedByYou)
    }
}

struct NotesModelTests {
    let store: NoteStore
    let model: NotesModel

    init() throws {
        store = try NoteStore.inMemory()
        model = NotesModel(store: store, processor: NoteProcessor(store: store))
    }

    @Test func scopesFilterNotesAndCountThem() throws {
        let travel = try store.createCategory(named: "Travel", createdBy: .ai)
        let shopping = try store.createCategory(named: "Shopping", createdBy: .ai)
        let flights = try store.createNote(text: "Flights", source: .typed)
        let tripod = try store.createNote(text: "Tripod", source: .typed)
        _ = try store.createNote(text: "Milk", source: .typed)
        let gone = try store.createNote(text: "Gone", source: .typed)
        try store.applySorting(noteID: flights.id, primary: travel.id, secondary: [])
        try store.applySorting(noteID: tripod.id, primary: shopping.id, secondary: [travel.id])
        try store.moveToRecentlyDeleted(gone.id)
        model.reload()

        #expect(model.count(.allNotes) == 3)
        #expect(model.count(.inbox) == 1)
        #expect(model.count(.category(travel.id)) == 2)
        #expect(model.count(.category(shopping.id)) == 1)
        #expect(model.count(.recentlyDeleted) == 1)
        #expect(model.categories(of: tripod.id).map(\.name) == ["Shopping", "Travel"])
    }

    @Test func searchLooksAcrossEveryNote() throws {
        let work = try store.createCategory(named: "Work", createdBy: .ai)
        let report = try store.createNote(text: "Quarterly report for Priya", source: .typed)
        try store.applySorting(noteID: report.id, primary: work.id, secondary: [])
        _ = try store.createNote(text: "Milk", source: .typed)
        model.reload()
        model.scope = .inbox
        model.searchText = "priya"
        #expect(model.visibleNotes.map(\.id) == [report.id])
    }

    @Test func revealSwitchesToAllNotesWhenTheNoteIsHidden() throws {
        let note = try store.createNote(text: "Milk", source: .typed)
        let work = try store.createCategory(named: "Work", createdBy: .ai)
        model.reload()
        model.scope = .category(work.id)
        model.reveal(note.id)
        #expect(model.scope == .allNotes)
        #expect(model.selectedNoteID == note.id)
    }

    @Test func switchingPagesClosesTheOpenNote() throws {
        let work = try store.createCategory(named: "Work", createdBy: .ai)
        let note = try store.createNote(text: "Quarterly report for Priya", source: .typed)
        try store.applySorting(noteID: note.id, primary: work.id, secondary: [])
        model.reload()
        for scope in [NotesModel.Scope.inbox, .category(work.id), .recentlyDeleted, .allNotes] {
            model.selectedNoteID = note.id
            model.scope = scope
            #expect(model.selectedNoteID == nil, "\(scope)")
        }
    }

    @Test func choosingTheSamePageKeepsTheOpenNote() throws {
        let note = try store.createNote(text: "Milk", source: .typed)
        model.reload()
        model.selectedNoteID = note.id
        model.scope = .allNotes
        #expect(model.selectedNoteID == note.id)
    }

    @Test func revealingAHiddenNoteStillOpensIt() throws {
        let note = try store.createNote(text: "Milk", source: .typed)
        let work = try store.createCategory(named: "Work", createdBy: .ai)
        let other = try store.createNote(text: "Report", source: .typed)
        try store.applySorting(noteID: other.id, primary: work.id, secondary: [])
        model.reload()
        model.scope = .category(work.id)
        model.selectedNoteID = other.id
        model.reveal(note.id)
        #expect(model.scope == .allNotes)
        #expect(model.selectedNoteID == note.id)
    }

    @Test func deletingTheSelectedNoteClearsTheSelection() throws {
        let note = try store.createNote(text: "Milk", source: .typed)
        model.reload()
        model.selectedNoteID = note.id
        model.deleteSelectedNote()
        #expect(model.selectedNoteID == nil)
        #expect(model.deletedNotes.map(\.id) == [note.id])
        model.restore(note.id)
        #expect(model.notes.map(\.id) == [note.id])
    }

    @Test func relatedNotesCarryTheirReason() throws {
        let flights = try store.createNote(text: "Book flights to Lisbon", source: .typed)
        let hotels = try store.createNote(text: "Hotels in Lisbon", source: .typed)
        let milk = try store.createNote(text: "Milk", source: .typed)
        try store.setFeatures(TextFeatures(embedding: nil, keywords: ["milk"]), for: milk.id)
        try store.setFeatures(TextFeatures(embedding: nil, keywords: ["flight", "lisbon"]), for: flights.id)
        try store.setFeatures(TextFeatures(embedding: nil, keywords: ["hotel", "lisbon"]), for: hotels.id)
        try store.suggestLink(between: flights.id, and: hotels.id, score: 0.4)
        model.reload()

        let related = model.related(to: flights.id)
        #expect(related.map(\.note.id) == [hotels.id])
        #expect(related.first?.reason == Strings.Notes.bothMention("Lisbon"))
        #expect(related.first?.isSuggestion == true)

        model.removeLink(between: flights.id, and: hotels.id)
        #expect(model.related(to: flights.id).isEmpty)
    }

    @Test func purgeRemovesNotesDeletedOverThirtyDaysAgo() throws {
        let note = try store.createNote(text: "Old", source: .typed)
        try store.moveToRecentlyDeleted(note.id, at: Date(timeIntervalSince1970: 0))
        model.purgeExpired(now: Date(timeIntervalSince1970: 31 * 86_400))
        #expect(model.deletedNotes.isEmpty)
    }
}
