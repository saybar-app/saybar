import Foundation

/// Which colours the scene behind the Notes window shows, as plain sRGB numbers
/// so the rules can be tested.
nonisolated enum ScenePalette {
    typealias RGB = SIMD3<Double>

    /// A category's colour and how many notes it holds.
    struct Source: Equatable, Sendable {
        var color: RGB
        var noteCount: Int
    }

    /// A soft patch of colour: `strength` is how far it is mixed from the base toward `color`.
    struct Bloom: Equatable, Sendable {
        var color: RGB
        var strength: Double
    }

    struct Strength: Equatable, Sendable {
        var minimum: Double
        var maximum: Double
        var accent: Double

        var middle: Double { (minimum + maximum) / 2 }
    }

    struct Palette: Equatable, Sendable {
        var base: RGB
        var blooms: [Bloom]
        var accent: Bloom
    }

    /// The biggest categories bloom strongest. With fewer than `minimumBlooms` categories their
    /// colours repeat more faintly; with none, `defaults` stand in. A `focus` colour (the category
    /// being viewed) takes over every category bloom.
    static func palette(
        base: RGB,
        sources: [Source],
        defaults: [RGB],
        focus: RGB?,
        accent: RGB,
        strength: Strength,
        limit: Int,
        minimumBlooms: Int
    ) -> Palette {
        let used = sources.enumerated()
            .filter { $0.element.noteCount > 0 }
            .sorted { ($0.element.noteCount, -$0.offset) > ($1.element.noteCount, -$1.offset) }
            .prefix(limit)
            .map(\.element)
        var blooms: [Bloom]
        if let focus {
            blooms = (0..<limit).map { Bloom(color: focus, strength: $0.isMultiple(of: 2) ? strength.maximum : strength.middle) }
        } else if let biggest = used.first?.noteCount {
            blooms = used.map { source in
                let share = Double(source.noteCount) / Double(biggest)
                return Bloom(color: source.color, strength: strength.minimum + (strength.maximum - strength.minimum) * share)
            }
            var index = 0
            while blooms.count < min(minimumBlooms, limit) {
                blooms.append(Bloom(color: used[index % used.count].color, strength: strength.minimum))
                index += 1
            }
        } else {
            blooms = defaults.prefix(limit).map { Bloom(color: $0, strength: strength.middle) }
        }
        return Palette(base: base, blooms: blooms, accent: Bloom(color: accent, strength: strength.accent))
    }

    /// The colour at a bloom's centre.
    static func peak(of bloom: Bloom, over base: RGB) -> RGB {
        mix(base, bloom.color, bloom.strength)
    }

    static func mix(_ a: RGB, _ b: RGB, _ fraction: Double) -> RGB {
        a + (b - a) * fraction
    }

    /// WCAG relative luminance of a gamma-encoded sRGB colour.
    static func luminance(_ color: RGB) -> Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.x) + 0.7152 * linear(color.y) + 0.0722 * linear(color.z)
    }

    /// WCAG contrast ratio, from 1 to 21.
    static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}
