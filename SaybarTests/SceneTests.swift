import AppKit
import Foundation
import Testing
@testable import Saybar

struct ScenePaletteTests {
    typealias RGB = ScenePalette.RGB
    let base = RGB(0.06, 0.07, 0.11)
    let accent = RGB(1, 0.72, 0.3)
    let strength = ScenePalette.Strength(minimum: 0.2, maximum: 0.4, accent: 0.2)
    let red = RGB(1, 0, 0), green = RGB(0, 1, 0), blue = RGB(0, 0, 1)

    func palette(_ sources: [ScenePalette.Source], focus: RGB? = nil) -> ScenePalette.Palette {
        ScenePalette.palette(base: base, sources: sources, defaults: [red, green, blue, accent], focus: focus, accent: accent, strength: strength, limit: 5, minimumBlooms: 4)
    }

    @Test func biggerCategoriesBloomStrongerAndComeFirst() {
        let result = palette([.init(color: red, noteCount: 2), .init(color: blue, noteCount: 8), .init(color: green, noteCount: 4)])
        #expect(result.blooms.prefix(3).map(\.color) == [blue, green, red])
        #expect(result.blooms[0].strength == strength.maximum)
        #expect(result.blooms[1].strength > result.blooms[2].strength)
        #expect(result.blooms[2].strength > strength.minimum)
    }

    @Test func emptyCategoriesDoNotBloom() {
        let result = palette([.init(color: red, noteCount: 0), .init(color: blue, noteCount: 3)])
        #expect(!result.blooms.contains { $0.color == red })
    }

    @Test func aFewCategoriesRepeatFaintlySoTheSceneIsNeverBare() {
        let result = palette([.init(color: red, noteCount: 3)])
        #expect(result.blooms.count == 4)
        #expect(result.blooms.allSatisfy { $0.color == red })
        #expect(result.blooms.dropFirst().allSatisfy { $0.strength == strength.minimum })
    }

    @Test func aNewUserGetsTheDefaultSet() {
        let result = palette([])
        #expect(result.blooms.map(\.color) == [red, green, blue, accent])
    }

    @Test func atMostFiveCategoriesBloom() {
        let sources = (1...8).map { ScenePalette.Source(color: RGB(Double($0) / 8, 0, 0), noteCount: $0) }
        #expect(palette(sources).blooms.count == 5)
        #expect(palette(sources).blooms[0].color == RGB(1, 0, 0))
    }

    @Test func choosingACategoryTintsEveryBloomButKeepsTheAccent() {
        let result = palette([.init(color: red, noteCount: 3), .init(color: blue, noteCount: 5)], focus: green)
        #expect(result.blooms.count == 5)
        #expect(result.blooms.allSatisfy { $0.color == green })
        #expect(result.accent.color == accent)
    }

    @Test func contrastMatchesWCAG() {
        #expect(abs(ScenePalette.contrast(RGB(0, 0, 0), RGB(1, 1, 1)) - 21) < 0.01)
        #expect(ScenePalette.contrast(red, red) == 1)
    }
}

/// text straight on the scene keeps at least 4.5:1 wherever blooms drift and
/// overlap, in light and dark, for every category colour.
@MainActor
struct SceneContrastTests {
    func palettes(dark: Bool) -> [ScenePalette.Palette] {
        let rgb = { (color: NSColor) in Tokens.Palette.sRGB(color, dark: dark) }
        let base = rgb(Tokens.Palette.sceneBaseNS)
        let colors = (0..<Tokens.Palette.categoryCount).map { rgb(Tokens.Palette.categoryNS($0)) }
        let strength = dark ? Tokens.Scene.darkStrength : Tokens.Scene.lightStrength
        let make = { (sources: [ScenePalette.Source], focus: ScenePalette.RGB?) in
            ScenePalette.palette(base: base, sources: sources, defaults: colors, focus: focus, accent: rgb(Tokens.Palette.accentNS),
                                 strength: strength, limit: Tokens.Scene.maxCategoryBlooms, minimumBlooms: Tokens.Scene.minimumBlooms)
        }
        // Every category open in turn, plus five equal categories all at full strength.
        let focused = colors.map { make([], $0) }
        let even = (0..<Tokens.Palette.categoryCount).map { offset in
            make((0..<5).map { ScenePalette.Source(color: colors[($0 + offset) % colors.count], noteCount: 10) }, nil)
        }
        return focused + even
    }

    @Test(arguments: [false, true])
    func textStaysReadableEverywhereTheBloomsGo(dark: Bool) {
        let ink = Tokens.Palette.sRGB(Tokens.Palette.inkNS, dark: dark)
        var worst = Double.infinity
        for size in [SIMD2<Double>(1_180, 760), SIMD2(760, 460), SIMD2(1_800, 1_100)] {
            let radius = Tokens.Scene.bloomRadius * (size * size).sum().squareRoot()
            for palette in palettes(dark: dark) {
                for elapsed in stride(from: 0.0, to: Tokens.Scene.cyclePeriod, by: Tokens.Scene.cyclePeriod / 12) {
                    let centres = SceneBlooms.centres(count: palette.blooms.count, size: size, elapsed: elapsed, period: Tokens.Scene.cyclePeriod, drift: Tokens.Scene.drift)
                    for x in stride(from: 0.0, through: size.x, by: size.x / 24) {
                        for y in stride(from: 0.0, through: size.y, by: size.y / 16) {
                            let behind = SceneBlooms.color(at: [x, y], palette: palette, centres: centres, radius: radius)
                            let quiet = ScenePalette.mix(behind, ink, Tokens.Palette.sceneQuietOpacity)
                            worst = min(worst, ScenePalette.contrast(ink, behind), ScenePalette.contrast(quiet, behind))
                        }
                    }
                }
            }
        }
        #expect(worst >= Tokens.Scene.minimumTextContrast, "worst contrast \(worst)")
    }

    /// Cards carry their own scrim: quiet text on a card, selected or not,
    /// keeps 4.5:1 over the brightest point of the scene.
    @Test(arguments: [false, true])
    func textOnCardsStaysReadable(dark: Bool) {
        let rgb = { (color: NSColor) in Tokens.Palette.sRGB(color, dark: dark) }
        let ink = rgb(Tokens.Palette.inkNS)
        let fill = rgb(Tokens.Palette.cardFillNS)
        let size = SIMD2<Double>(1_180, 760)
        let radius = Tokens.Scene.bloomRadius * (size * size).sum().squareRoot()
        var worst = Double.infinity
        for palette in palettes(dark: dark) {
            let centres = SceneBlooms.centres(count: palette.blooms.count, size: size, elapsed: 0, period: Tokens.Scene.cyclePeriod, drift: Tokens.Scene.drift)
            // The brightest or darkest spot is at a bloom's centre or on the bare base.
            for point in centres + [[size.x / 2, 0]] {
                let behind = SceneBlooms.color(at: point, palette: palette, centres: centres, radius: radius)
                let card = ScenePalette.mix(behind, fill, Tokens.Palette.cardFillOpacity)
                let tints = (0..<Tokens.Palette.categoryCount).map { rgb(Tokens.Palette.categoryNS($0)) }
                for surface in [card] + tints.map({ ScenePalette.mix(card, $0, Tokens.Palette.cardSelectedTint) }) {
                    let quiet = ScenePalette.mix(surface, ink, Tokens.Palette.quietOpacity)
                    worst = min(worst, ScenePalette.contrast(ink, surface), ScenePalette.contrast(quiet, surface))
                }
            }
        }
        #expect(worst >= Tokens.Scene.minimumTextContrast, "worst contrast \(worst)")
    }

    @Test func darkBaseIsDeepInkAndLightBaseIsWarmPaper() {
        let dark = Tokens.Palette.sRGB(Tokens.Palette.sceneBaseNS, dark: true)
        let light = Tokens.Palette.sRGB(Tokens.Palette.sceneBaseNS, dark: false)
        #expect(ScenePalette.luminance(dark) < 0.02)
        #expect(ScenePalette.luminance(light) > 0.85)
        #expect(light.x > light.z)
    }
}

struct SceneBloomsTests {
    @Test func bloomsWanderNearTheirAnchorsAndLoopOncePerPeriod() {
        for (index, anchor) in SceneBlooms.categoryAnchors.enumerated() {
            for elapsed in stride(from: 0.0, to: 150, by: 2.5) {
                let p = SceneBlooms.position(of: anchor, index: index, elapsed: elapsed, period: 75, drift: 0.07)
                #expect(abs(p.x - anchor.x) <= 0.07 + 1e-9 && abs(p.y - anchor.y) <= 0.07 + 1e-9)
                let later = SceneBlooms.position(of: anchor, index: index, elapsed: elapsed + 75, period: 75, drift: 0.07)
                #expect(abs(p.x - later.x) < 1e-9 && abs(p.y - later.y) < 1e-9)
            }
        }
    }

    @Test func opacityFallsFromTheStrengthAtTheCentreToNothingAtTheRadius() {
        #expect(SceneBlooms.opacity(strength: 0.4, distance: 0, radius: 100) == 0.4)
        #expect(SceneBlooms.opacity(strength: 0.4, distance: 100, radius: 100) == 0)
        #expect(SceneBlooms.opacity(strength: 0.4, distance: 250, radius: 100) == 0)
        var last = 1.0
        for d in stride(from: 0.0, through: 100, by: 5) {
            let o = SceneBlooms.opacity(strength: 1, distance: d, radius: 100)
            #expect(o <= last && o <= 1 - d / 100 + 1e-9)
            last = o
        }
    }

    @Test func farFromEveryBloomTheSceneIsItsBase() {
        let palette = ScenePalette.Palette(base: [0.1, 0.1, 0.1], blooms: [.init(color: [1, 0, 0], strength: 0.5)], accent: .init(color: [0, 0, 1], strength: 0.2))
        let color = SceneBlooms.color(at: [0, 0], palette: palette, centres: [[1_000, 1_000], [2_000, 0]], radius: 100)
        #expect(color == palette.base)
        let centre = SceneBlooms.color(at: [1_000, 1_000], palette: palette, centres: [[1_000, 1_000], [2_000, 0]], radius: 100)
        #expect(abs(centre.x - 0.55) < 1e-9)
    }
}

struct SceneClockTests {
    let t0 = Date(timeIntervalSince1970: 1_000)

    @Test func pausingFreezesTimeAndResumingContinues() {
        var clock = SceneClock()
        clock.setRunning(true, at: t0)
        #expect(clock.elapsed(at: t0.addingTimeInterval(10)) == 10)
        clock.setRunning(false, at: t0.addingTimeInterval(10))
        #expect(clock.elapsed(at: t0.addingTimeInterval(500)) == 10)
        clock.setRunning(true, at: t0.addingTimeInterval(500))
        #expect(clock.elapsed(at: t0.addingTimeInterval(505)) == 15)
    }

    @Test func repeatedCallsChangeNothing() {
        var clock = SceneClock()
        clock.setRunning(true, at: t0)
        clock.setRunning(true, at: t0.addingTimeInterval(5))
        #expect(clock.elapsed(at: t0.addingTimeInterval(6)) == 6)
        clock.setRunning(false, at: t0.addingTimeInterval(6))
        clock.setRunning(false, at: t0.addingTimeInterval(9))
        #expect(clock.elapsed(at: t0.addingTimeInterval(20)) == 6)
    }
}

struct TitleCaseTests {
    @Test func capitalisesLowercaseWordsOnly() {
        #expect(TitleCase.apply("trip") == "Trip")
        #expect(TitleCase.apply("side projects") == "Side Projects")
        #expect(TitleCase.apply("Learning") == "Learning")
        #expect(TitleCase.apply("iOS ideas") == "iOS Ideas")
        #expect(TitleCase.apply("home & garden") == "Home & Garden")
        #expect(TitleCase.apply("") == "")
    }

    @Test func theStoredNameIsUntouched() {
        let category = Category(id: UUID(), name: "studio", colorIndex: 0, createdAt: .now, createdBy: .ai)
        #expect(category.displayName == "Studio")
        #expect(category.name == "studio")
    }
}
