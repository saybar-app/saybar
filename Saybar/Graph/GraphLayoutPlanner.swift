import Foundation

/// Turns graph data into a force layout problem: where each node starts, how hard it pushes,
/// and how long each edge wants to be. Nodes placed before keep their place, so adding a note
/// nudges the graph instead of reshuffling it.
nonisolated enum GraphLayoutPlanner {
    // each note pulled firmly to its own hub, hubs repel each other, suggested
    // links exert no force.
    static let hubCharge = -700.0
    static let noteCharge = -22.0
    static let primaryLength = 38.0
    static let secondaryLength = 140.0
    static let confirmedLength = 70.0
    static let hubRingSpacing = 140.0
    static let freshTicks = 240
    static let adjustTicks = 160
    static let adjustAlpha = 0.35

    struct Plan: Sendable {
        var start: [SIMD2<Double>]
        var charges: [Double]
        var springs: [ForceLayout.Spring]
        /// Every node already had a position: a gentle adjustment is enough.
        var isIncremental: Bool
        /// Nothing changed: the cached positions can be used as they are.
        var isUnchanged: Bool
    }

    static func plan(for data: GraphData, cached: [GraphNodeID: SIMD2<Double>]) -> Plan {
        let hubIndexes = data.nodes.indices.filter { data.nodes[$0].isCategory }
        var start = Array(repeating: SIMD2<Double>(0, 0), count: data.nodes.count)
        var placedFresh = 0

        // Hubs: where they were, or evenly round a ring sized to how many there are.
        let ringRadius = hubRingSpacing * Double(hubIndexes.count).squareRoot()
        for (order, index) in hubIndexes.enumerated() {
            if let known = cached[data.nodes[index].id] {
                start[index] = known
            } else {
                let angle = Double(order) / Double(max(hubIndexes.count, 1)) * 2 * .pi
                start[index] = hubIndexes.count == 1 ? .zero : SIMD2(cos(angle), sin(angle)) * ringRadius
                placedFresh += 1
            }
        }

        // Notes: where they were, or in a sunflower spiral round their primary hub.
        var primaryHub: [Int: Int] = [:]
        for edge in data.edges {
            if case .membership(isPrimary: true) = edge.kind { primaryHub[edge.a] = edge.b }
        }
        var spiralCount: [Int: Int] = [:]
        for index in data.nodes.indices where !data.nodes[index].isCategory {
            if let known = cached[data.nodes[index].id] {
                start[index] = known
                continue
            }
            placedFresh += 1
            let hub = primaryHub[index] ?? -1
            let step = spiralCount[hub, default: 0] + 1
            spiralCount[hub] = step
            let radius = 10 * Double(step).squareRoot() + 18
            let angle = Double(step) * 2.399_963
            let centre = hub >= 0 ? start[hub] : .zero
            start[index] = centre + SIMD2(cos(angle), sin(angle)) * radius
        }

        let charges = data.nodes.map { $0.isCategory ? hubCharge : noteCharge }
        let springs = data.edges.compactMap { edge -> ForceLayout.Spring? in
            switch edge.kind {
            case .membership(isPrimary: true): ForceLayout.Spring(a: edge.a, b: edge.b, length: primaryLength, stiffness: 1)
            case .membership(isPrimary: false): ForceLayout.Spring(a: edge.a, b: edge.b, length: secondaryLength, stiffness: 0.06)
            case .suggested: nil
            case .confirmed: ForceLayout.Spring(a: edge.a, b: edge.b, length: confirmedLength, stiffness: 0.08)
            }
        }
        let allKnown = placedFresh == 0
        return Plan(start: start, charges: charges, springs: springs, isIncremental: allKnown || placedFresh * 10 < data.nodes.count, isUnchanged: allKnown)
    }

    /// Runs the layout to rest. Pure and off the main actor.
    static func settle(_ plan: Plan) -> [SIMD2<Double>] {
        guard !plan.start.isEmpty else { return [] }
        var layout = ForceLayout(
            positions: plan.start,
            charges: plan.charges,
            springs: plan.springs,
            startAlpha: plan.isIncremental ? adjustAlpha : 1,
            ticks: plan.isIncremental ? adjustTicks : freshTicks
        )
        layout.run()
        return layout.positions
    }
}
