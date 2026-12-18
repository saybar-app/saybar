import Foundation

/// Where the scene's blooms sit and how they drift. Each bloom is a soft round
/// patch whose opacity falls from its strength at the centre to nothing at its radius; they wander
/// on slow loops around fixed anchors. Plain numbers, so the layout can be tested.
nonisolated enum SceneBlooms {
    typealias Point = SIMD2<Double>

    /// Anchors in the unit square (y down) for category blooms, biggest category first, spread
    /// so base colour shows between them. The last anchor is the marigold accent.
    static let categoryAnchors: [Point] = [[0.2, 0.18], [0.8, 0.84], [0.82, 0.2], [0.18, 0.82], [0.52, 0.5]]
    static let accentAnchor: Point = [1.0, 0.52]

    /// Opacity at fractions of the radius, relative to the bloom's strength: a soft falloff that
    /// stays under a straight line, so two blooms overlapping never exceed one at full strength by much.
    static let falloffLocations: [Double] = [0, 0.4, 0.75, 1]
    static let falloffOpacity: [Double] = [1, 0.5, 0.15, 0]

    /// The bloom's centre in the unit square after `elapsed` seconds; loops every `period`.
    static func position(of anchor: Point, index: Int, elapsed: TimeInterval, period: TimeInterval, drift: Double) -> Point {
        let phase = (elapsed / period).truncatingRemainder(dividingBy: 1) * 2 * .pi
        let seed = Double(index) * 2.39996
        return anchor + drift * Point(sin(phase + seed), sin(2 * phase + seed * 1.7))
    }

    /// Opacity of a bloom of `strength` at `distance` from its centre, with radius `radius`.
    static func opacity(strength: Double, distance: Double, radius: Double) -> Double {
        let t = distance / radius
        guard t < 1 else { return 0 }
        for i in 1..<falloffLocations.count where t <= falloffLocations[i] {
            let span = (t - falloffLocations[i - 1]) / (falloffLocations[i] - falloffLocations[i - 1])
            return strength * (falloffOpacity[i - 1] + (falloffOpacity[i] - falloffOpacity[i - 1]) * span)
        }
        return 0
    }

    /// The colour at `point` (in points), painting each bloom over the base in order.
    static func color(
        at point: Point,
        palette: ScenePalette.Palette,
        centres: [Point],
        radius: Double
    ) -> ScenePalette.RGB {
        let blooms = palette.blooms + [palette.accent]
        var color = palette.base
        for (bloom, centre) in zip(blooms, centres) {
            let distance = ((point - centre) * (point - centre)).sum().squareRoot()
            color = ScenePalette.mix(color, bloom.color, opacity(strength: bloom.strength, distance: distance, radius: radius))
        }
        return color
    }

    /// Every bloom's centre in points for a scene of `size`, category blooms then the accent.
    static func centres(count: Int, size: Point, elapsed: TimeInterval, period: TimeInterval, drift: Double) -> [Point] {
        let anchors = Array(categoryAnchors.prefix(count)) + [accentAnchor]
        return anchors.enumerated().map { index, anchor in
            position(of: anchor, index: index, elapsed: elapsed, period: period, drift: drift) * size
        }
    }
}

/// Time for the drift that only runs while the scene is moving, so pausing and resuming
/// continues where it stopped instead of jumping.
nonisolated struct SceneClock: Equatable, Sendable {
    private var banked: TimeInterval = 0
    private var runningSince: Date?

    mutating func setRunning(_ running: Bool, at date: Date) {
        if running, runningSince == nil {
            runningSince = date
        } else if !running, let since = runningSince {
            banked += date.timeIntervalSince(since)
            runningSince = nil
        }
    }

    func elapsed(at date: Date) -> TimeInterval {
        banked + (runningSince.map { max(0, date.timeIntervalSince($0)) } ?? 0)
    }
}
