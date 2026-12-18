import Foundation
import Testing
@testable import Saybar

struct LinkStoreTests {
    let store: NoteStore
    let first: Note
    let second: Note

    init() throws {
        store = try NoteStore.inMemory()
        first = try store.createNote(text: "Buy a tripod", source: .typed)
        second = try store.createNote(text: "Camera stand for photos", source: .voice)
    }

    @Test func pairOrderDoesNotMatter() throws {
        try store.suggestLink(between: second.id, and: first.id, score: 0.7)
        let link = try #require(try store.link(between: first.id, and: second.id))
        #expect(link.status == .suggested)
        #expect(link.origin == .ai)
        #expect(link.score == 0.7)
        #expect(try store.links(for: first.id).count == 1)
        #expect(try store.links(for: second.id).count == 1)
    }

    @Test func selfLinksAreRejected() throws {
        #expect(throws: SelfLinkError.self) {
            try store.suggestLink(between: first.id, and: first.id, score: 1)
        }
    }

    @Test func aRemovedLinkIsNeverSuggestedAgain() throws {
        try store.suggestLink(between: first.id, and: second.id, score: 0.7)
        try store.removeLink(first.id, second.id)

        let applied = try store.suggestLink(between: first.id, and: second.id, score: 0.95)

        #expect(!applied)
        let link = try #require(try store.link(between: first.id, and: second.id))
        #expect(link.status == .dismissed)
        #expect(try store.links(for: first.id).isEmpty)
        #expect(try store.links(for: first.id, includeDismissed: true).count == 1)
    }

    @Test func aConfirmedLinkIsNotDowngraded() throws {
        try store.suggestLink(between: first.id, and: second.id, score: 0.7)
        try store.confirmLink(first.id, second.id)
        try store.suggestLink(between: first.id, and: second.id, score: 0.71)
        let link = try #require(try store.link(between: first.id, and: second.id))
        #expect(link.status == .confirmed)
        #expect(link.origin == .user)
    }

    @Test func aSuggestionRefreshesItsScore() throws {
        try store.suggestLink(between: first.id, and: second.id, score: 0.7)
        #expect(try store.suggestLink(between: first.id, and: second.id, score: 0.8))
        #expect(try store.link(between: first.id, and: second.id)?.score == 0.8)
    }

    @Test func linkingByHandOverridesADismissal() throws {
        try store.suggestLink(between: first.id, and: second.id, score: 0.7)
        try store.removeLink(first.id, second.id)
        try store.linkByUser(second.id, first.id)
        let link = try #require(try store.link(between: first.id, and: second.id))
        #expect(link.status == .confirmed)
        #expect(link.origin == .user)
    }

    @Test func linksComeStrongestFirst() throws {
        let third = try store.createNote(text: "Lens cap", source: .typed)
        try store.suggestLink(between: first.id, and: second.id, score: 0.6)
        try store.suggestLink(between: first.id, and: third.id, score: 0.9)
        let others = try store.links(for: first.id).map { $0.other(than: first.id) }
        #expect(others == [third.id, second.id])
    }
}
