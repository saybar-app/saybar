import AppKit
import Carbon.HIToolbox
import Foundation
import Testing
@testable import Saybar

struct ShortcutRulesTests {
    let defaults: [ShortcutAction: KeyCombo] = Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.map { ($0, $0.defaultCombo) })

    @Test func theDefaultsAreAllUsable() {
        for action in ShortcutAction.allCases {
            #expect(ShortcutRules.problem(with: action.defaultCombo, for: action, among: defaults) == nil)
        }
    }

    @Test func aGlobalShortcutNeedsControlOptionOrCommand() {
        let plain = KeyCombo(keyCode: UInt32(kVK_ANSI_N), carbonModifiers: 0)
        let shifted = KeyCombo(keyCode: UInt32(kVK_ANSI_N), carbonModifiers: UInt32(shiftKey))
        #expect(ShortcutRules.problem(with: plain, for: .typedNote, among: defaults) == .needsModifier)
        #expect(ShortcutRules.problem(with: shifted, for: .typedNote, among: defaults) == .needsModifier)
    }

    @Test func escapeAndSystemShortcutsAreReserved() {
        let escape = KeyCombo(keyCode: UInt32(kVK_Escape), carbonModifiers: UInt32(controlKey))
        let quit = KeyCombo(keyCode: UInt32(kVK_ANSI_Q), carbonModifiers: UInt32(cmdKey))
        #expect(ShortcutRules.problem(with: escape, for: .voiceNote, among: defaults) == .reserved)
        #expect(ShortcutRules.problem(with: quit, for: .openNotes, among: defaults) == .reserved)
    }

    @Test func twoActionsCantShareAShortcut() {
        #expect(ShortcutRules.problem(with: KeyCombo.typedNote, for: .openNotes, among: defaults) == .sameAs(.typedNote))
    }

    @Test func aKeyPressBecomesAShortcutWithItsGlyphs() {
        let combo = KeyCombo(keyCode: UInt16(kVK_F5), modifiers: [.command, .shift])
        #expect(combo.modifierGlyphs == ["⇧", "⌘"])
        #expect(combo.keyGlyph == "F5")
        #expect(KeyCombo(keyCode: UInt16(kVK_ANSI_7), modifiers: [.option]).keyGlyph == "7")
    }
}

struct MarkdownExportTests {
    let utc = TimeZone(identifier: "UTC")!

    func note(_ text: String, at seconds: TimeInterval, source: NoteSource = .typed) -> Note {
        let date = Date(timeIntervalSince1970: 1_796_000_000 + seconds)
        return Note(id: UUID(), text: text, createdAt: date, updatedAt: date, source: source, embedding: nil, keywords: nil, deletedAt: nil)
    }

    @Test func oneFileANoteNamedByTimeAndFirstWords() {
        let tickets = note("Book the train tickets: Lisbon/Porto?", at: 0, source: .voice)
        let files = MarkdownExporter.files(for: [.init(note: tickets, categories: ["Trip"])], links: [], timeZone: utc)
        #expect(files.map(\.name) == ["2026-11-30 0053 Book the train tickets LisbonPorto.md"])
        #expect(files[0].contents == """
        ---
        created: 2026-11-30T00:53:20Z
        source: voice
        categories: ["Trip"]
        ---

        Book the train tickets: Lisbon/Porto?

        """)
    }

    @Test func sameNamesGetANumberAndConfirmedLinksPointBothWays() {
        let first = note("Milk", at: 0)
        let second = note("Milk", at: 10)
        let eggs = note("Eggs and \"bread\"", at: 20)
        let files = MarkdownExporter.files(
            for: [.init(note: eggs, categories: [#"Shop "ping""#]), .init(note: first, categories: []), .init(note: second, categories: [])],
            links: [(first.id, eggs.id)],
            timeZone: utc
        )
        #expect(files.map(\.name) == [
            "2026-11-30 0053 Milk.md",
            "2026-11-30 0053 Milk 2.md",
            "2026-11-30 0053 Eggs and bread.md",
        ])
        #expect(files[0].contents.hasSuffix("Related: [[2026-11-30 0053 Eggs and bread]]\n"))
        #expect(files[2].contents.hasSuffix("Related: [[2026-11-30 0053 Milk]]\n"))
        #expect(!files[1].contents.contains("Related"))
        #expect(files[2].contents.contains(#"categories: ["Shop \"ping\""]"#))
    }
}

struct EraseEverythingTests {
    @Test func eraseLeavesAnEmptyWorkingStore() throws {
        let store = try NoteStore.inMemory()
        let trip = try store.createCategory(named: "Trip", createdBy: .ai)
        let a = try store.createNote(text: "Book the train tickets", source: .typed)
        let b = try store.createNote(text: "Pack the camera", source: .typed)
        try store.applySorting(noteID: a.id, primary: trip.id, secondary: [])
        try store.refile(noteID: b.id, to: trip.id)
        try store.linkByUser(a.id, b.id)
        try store.moveToRecentlyDeleted(b.id)

        try store.eraseEverything()

        #expect(try store.notes().isEmpty)
        #expect(try store.deletedNotes().isEmpty)
        #expect(try store.categories().isEmpty)
        #expect(try store.activeLinks().isEmpty)
        #expect(try store.recentCorrections().isEmpty)
        _ = try store.createNote(text: "A fresh start", source: .typed)
        #expect(try store.notes().count == 1)
    }
}

struct PreferencesTests {
    func scratchDefaults() -> UserDefaults {
        let name = "SaybarTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func shortcutsStartAtTheirDefaultsAndSurviveARestart() {
        let defaults = scratchDefaults()
        let preferences = Preferences(defaults: defaults)
        #expect(preferences.shortcuts[.voiceNote] == .voiceNote)
        let custom = KeyCombo(keyCode: UInt32(kVK_ANSI_J), carbonModifiers: UInt32(cmdKey | optionKey))
        preferences.shortcuts[.typedNote] = custom
        let reopened = Preferences(defaults: defaults)
        #expect(reopened.shortcuts[.typedNote] == custom)
        #expect(reopened.shortcuts[.openNotes] == .openNotes)
    }

    @Test func theMenuBarIconShowsByDefaultAndReportsChanges() {
        let preferences = Preferences(defaults: scratchDefaults())
        #expect(preferences.showsMenuBarIcon)
        #expect(!preferences.hasSeenWelcome)
        var reported: Bool?
        preferences.onMenuBarIconChange = { reported = $0 }
        preferences.showsMenuBarIcon = false
        #expect(reported == false)
    }
}

struct WelcomeModelTests {
    @Test func stepsGoForwardAndBackWithinThree() {
        let model = WelcomeModel()
        #expect(model.step == .intro)
        model.back()
        #expect(model.step == .intro)
        model.next()
        model.next()
        #expect(model.step == .tryIt && model.isLastStep)
        model.next()
        #expect(model.step == .tryIt)
        model.back()
        #expect(model.step == .microphone)
    }
}

@MainActor
struct ArtworkTests {
    @Test func everyMascotPoseAndTheMenuBarIconsLoad() {
        for pose in [Mascot.Pose.idle, .listening, .done, .asleep] {
            #expect(NSImage(named: pose.imageName) != nil, "\(pose.imageName)")
        }
        for name in [Tokens.Artwork.menuBarIcon, Tokens.Artwork.menuBarIconFilled] {
            let image = NSImage(named: name)
            #expect(image?.isTemplate == true, "\(name) should be a template, so macOS tints it")
            #expect(image?.size == NSSize(width: 18, height: 18), "\(name)")
        }
    }

    @Test func theIdlePoseUsesTheLargeImage() {
        #expect(Mascot.Pose.idle.imageName == "mascot-idle-large")
        #expect((NSImage(named: Mascot.Pose.idle.imageName)?.representations.first?.pixelsWide ?? 0) >= 1_000)
    }
}
