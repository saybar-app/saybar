import Foundation

/// The graph's sizes and timings as plain numbers, so they can be tested.
nonisolated enum GraphGeometry {
    /// A hub's orb grows with its notes, from `minimum` points across to `maximum` at `fullAt` notes.
    static func hubDiameter(noteCount: Int, minimum: Double, maximum: Double, fullAt: Int) -> Double {
        let share = min(1, (Double(max(noteCount, 1)) / Double(max(fullAt, 1))).squareRoot())
        return minimum + (maximum - minimum) * share
    }

    /// When each note blooms in: after the hubs, nearest its hub first, the last starting by
    /// `start + spread` so the whole entrance fits its time.
    static func entranceDelays(distances: [Double], start: Double, spread: Double) -> [Double] {
        guard distances.count > 1 else { return distances.map { _ in start } }
        let order = distances.indices.sorted { distances[$0] < distances[$1] }
        var delays = Array(repeating: start, count: distances.count)
        for (rank, index) in order.enumerated() {
            delays[index] = start + spread * Double(rank) / Double(distances.count - 1)
        }
        return delays
    }

    /// The pan (view-centre offset) that puts `point` (world) at `target` (view, relative to its
    /// centre) at `zoom`.
    static func pan(centring point: SIMD2<Double>, at target: SIMD2<Double>, zoom: Double) -> SIMD2<Double> {
        target - point * zoom
    }

    /// A node's idle wander: how far and how slowly, different for each node but repeatable.
    static func drift(for index: Int, amplitude: Double, shortestPeriod: Double, longestPeriod: Double) -> (dx: Double, dy: Double, periodX: Double, periodY: Double, phase: Double) {
        let seed = Double((index &* 2_654_435_761) % 1_000) / 1_000
        let span = longestPeriod - shortestPeriod
        return (
            dx: amplitude,
            dy: amplitude,
            periodX: shortestPeriod + span * seed,
            periodY: shortestPeriod + span * (1 - seed),
            phase: seed
        )
    }
}
