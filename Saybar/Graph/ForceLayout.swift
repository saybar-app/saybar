import Foundation

/// A force-directed layout in the style of d3-force: springs along edges, Barnes–Hut repulsion
/// between all nodes, and a gentle pull to the centre. It cools over a fixed number of ticks,
/// then rests. Pure value type, so it runs off the main actor.
nonisolated struct ForceLayout: Sendable {
    struct Spring: Sendable {
        let a: Int
        let b: Int
        let length: Double
        /// 0…1; multiplied by d3's default of 1 / the smaller degree.
        let stiffness: Double
    }

    static let alphaMin = 0.001
    static let velocityKeep = 0.6
    static let gravity = 0.04
    /// Barnes–Hut accuracy: cells smaller than this fraction of their distance act as one body.
    static let theta = 0.9

    private(set) var x: [Double]
    private(set) var y: [Double]
    private var vx: [Double]
    private var vy: [Double]
    private let charge: [Double]
    private let springs: [Spring]
    private let springStrength: [Double]
    private let springBias: [Double]
    private(set) var alpha: Double
    private let alphaDecay: Double

    /// - Parameters:
    ///   - startAlpha: 1 for a fresh layout; lower to gently adjust an existing one.
    ///   - ticks: how many steps it takes to cool to rest.
    init(positions: [SIMD2<Double>], charges: [Double], springs: [Spring], startAlpha: Double = 1, ticks: Int = 300) {
        x = positions.map(\.x)
        y = positions.map(\.y)
        vx = Array(repeating: 0, count: positions.count)
        vy = Array(repeating: 0, count: positions.count)
        charge = charges
        self.springs = springs
        alpha = startAlpha
        alphaDecay = 1 - pow(Self.alphaMin / max(startAlpha, Self.alphaMin * 1.0001), 1 / Double(max(ticks, 1)))

        var degree = Array(repeating: 0, count: positions.count)
        for spring in springs {
            degree[spring.a] += 1
            degree[spring.b] += 1
        }
        springStrength = springs.map { $0.stiffness / Double(max(min(degree[$0.a], degree[$0.b]), 1)) }
        springBias = springs.map { Double(degree[$0.a]) / Double(max(degree[$0.a] + degree[$0.b], 1)) }
    }

    var isSettled: Bool { alpha < Self.alphaMin }

    var positions: [SIMD2<Double>] {
        zip(x, y).map { SIMD2($0, $1) }
    }

    mutating func run() {
        while !isSettled {
            tick()
        }
    }

    mutating func tick() {
        alpha += (0 - alpha) * alphaDecay
        applySprings()
        applyRepulsion()
        let count = x.count
        for index in 0..<count {
            vx[index] -= x[index] * Self.gravity * alpha
            vy[index] -= y[index] * Self.gravity * alpha
            vx[index] *= Self.velocityKeep
            vy[index] *= Self.velocityKeep
            x[index] += vx[index]
            y[index] += vy[index]
        }
    }

    // MARK: Forces

    private mutating func applySprings() {
        for (index, spring) in springs.enumerated() {
            var dx = x[spring.b] + vx[spring.b] - x[spring.a] - vx[spring.a]
            var dy = y[spring.b] + vy[spring.b] - y[spring.a] - vy[spring.a]
            if dx == 0 && dy == 0 { dx = Self.jitter(index) }
            let distance = (dx * dx + dy * dy).squareRoot()
            guard distance > 0 else { continue }
            let pull = (distance - spring.length) / distance * alpha * springStrength[index]
            dx *= pull
            dy *= pull
            let bias = springBias[index]
            vx[spring.b] -= dx * bias
            vy[spring.b] -= dy * bias
            vx[spring.a] += dx * (1 - bias)
            vy[spring.a] += dy * (1 - bias)
        }
    }

    private mutating func applyRepulsion() {
        let tree = QuadTree(x: x, y: y, charge: charge)
        let theta2 = Self.theta * Self.theta
        let alpha = self.alpha
        // Deep enough for the tree's maximum depth with four children per level.
        let stack = UnsafeMutablePointer<Int32>.allocate(capacity: 4 * 32)
        defer { stack.deallocate() }
        x.withUnsafeBufferPointer { px in
            y.withUnsafeBufferPointer { py in
                charge.withUnsafeBufferPointer { pc in
                    vx.withUnsafeMutableBufferPointer { pvx in
                        vy.withUnsafeMutableBufferPointer { pvy in
                            tree.withBuffers { cellBuffer, orderBuffer in
                                guard let cells = cellBuffer.baseAddress, let order = orderBuffer.baseAddress,
                                      let xs = px.baseAddress, let ys = py.baseAddress, let charges = pc.baseAddress else { return }
                                for body in 0..<px.count {
                                    let bx = xs[body]
                                    let by = ys[body]
                                    var fx = 0.0
                                    var fy = 0.0
                                    var depth = 1
                                    stack[0] = 0
                                    while depth > 0 {
                                        depth -= 1
                                        let cell = cells + Int(stack[depth])
                                        var dx = cell.pointee.cx - bx
                                        var dy = cell.pointee.cy - by
                                        var distance2 = dx * dx + dy * dy
                                        let firstChild = Int(cell.pointee.firstChild)
                                        if firstChild >= 0 {
                                            let size = cell.pointee.size
                                            if size * size / theta2 < distance2 {
                                                if distance2 < 1 { distance2 = distance2.squareRoot() }
                                                let push = cell.pointee.charge * alpha / distance2
                                                fx += dx * push
                                                fy += dy * push
                                            } else {
                                                for child in firstChild..<(firstChild + 4) where cells[child].count > 0 {
                                                    stack[depth] = Int32(child)
                                                    depth += 1
                                                }
                                            }
                                            continue
                                        }
                                        let start = Int(cell.pointee.leafStart)
                                        for slot in start..<(start + Int(cell.pointee.count)) {
                                            let other = order[slot]
                                            if other == body { continue }
                                            dx = xs[other] - bx
                                            dy = ys[other] - by
                                            if dx == 0 && dy == 0 { dx = Self.jitter(body + other) }
                                            distance2 = dx * dx + dy * dy
                                            if distance2 < 1 { distance2 = distance2.squareRoot() }
                                            guard distance2 > 0 else { continue }
                                            let push = charges[other] * alpha / distance2
                                            fx += dx * push
                                            fy += dy * push
                                        }
                                    }
                                    pvx[body] += fx
                                    pvy[body] += fy
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// A tiny, repeatable, never-zero nudge so two nodes on the same spot can push apart.
    private static func jitter(_ seed: Int) -> Double {
        let magnitude = Double(seed % 13 + 1) * 1e-6
        return seed % 2 == 0 ? magnitude : -magnitude
    }
}

/// Barnes–Hut quadtree, rebuilt each tick: each cell knows its total charge and its centre of
/// charge, so far-away groups of nodes push as one. Bodies are partitioned in place through one
/// scratch buffer, so building it allocates almost nothing.
nonisolated private struct QuadTree {
    struct Cell {
        var cx = 0.0
        var cy = 0.0
        var charge = 0.0
        var size = 0.0
        /// Index of the first of four children, or -1 for a leaf.
        var firstChild: Int32 = -1
        var leafStart: Int32 = 0
        var count: Int32 = 0
    }

    private static let maximumDepth = 24
    private static let leafCapacity = 4

    private(set) var cells: [Cell] = []
    private(set) var order: [Int] = []

    init(x: [Double], y: [Double], charge: [Double]) {
        guard !x.isEmpty else { return }
        var minX = x[0], maxX = x[0], minY = y[0], maxY = y[0]
        for index in x.indices {
            minX = min(minX, x[index]); maxX = max(maxX, x[index])
            minY = min(minY, y[index]); maxY = max(maxY, y[index])
        }
        let size = max(maxX - minX, maxY - minY, 1)
        var order = Array(x.indices)
        var scratch = order
        var cells: [Cell] = [Cell()]
        cells.reserveCapacity(x.count)
        x.withUnsafeBufferPointer { px in
            y.withUnsafeBufferPointer { py in
                charge.withUnsafeBufferPointer { pc in
                    order.withUnsafeMutableBufferPointer { po in
                        scratch.withUnsafeMutableBufferPointer { ps in
                            Self.build(into: &cells, cell: 0, lower: 0, upper: px.count, x0: minX, y0: minY, size: size, depth: 0,
                                       x: px, y: py, charge: pc, order: po, scratch: ps)
                        }
                    }
                }
            }
        }
        self.cells = cells
        self.order = order
    }

    func withBuffers<R>(_ body: (UnsafeBufferPointer<Cell>, UnsafeBufferPointer<Int>) -> R) -> R {
        cells.withUnsafeBufferPointer { cellBuffer in
            order.withUnsafeBufferPointer { orderBuffer in
                body(cellBuffer, orderBuffer)
            }
        }
    }

    private static func build(
        into cells: inout [Cell], cell: Int, lower: Int, upper: Int, x0: Double, y0: Double, size: Double, depth: Int,
        x: UnsafeBufferPointer<Double>, y: UnsafeBufferPointer<Double>, charge: UnsafeBufferPointer<Double>,
        order: UnsafeMutableBufferPointer<Int>, scratch: UnsafeMutableBufferPointer<Int>
    ) {
        var total = 0.0, weight = 0.0, sumX = 0.0, sumY = 0.0
        for slot in lower..<upper {
            let body = order[slot]
            let strength = abs(charge[body])
            total += charge[body]
            weight += strength
            sumX += x[body] * strength
            sumY += y[body] * strength
        }
        cells[cell].size = size
        cells[cell].count = Int32(upper - lower)
        cells[cell].charge = total
        cells[cell].cx = weight > 0 ? sumX / weight : x[order[lower]]
        cells[cell].cy = weight > 0 ? sumY / weight : y[order[lower]]

        guard upper - lower > leafCapacity, depth < maximumDepth else {
            cells[cell].leafStart = Int32(lower)
            return
        }

        // Counting sort of the range into the four quadrants, through the scratch buffer.
        let half = size / 2
        let midX = x0 + half, midY = y0 + half
        var counts = (0, 0, 0, 0)
        for slot in lower..<upper {
            let body = order[slot]
            switch (x[body] >= midX ? 1 : 0) + (y[body] >= midY ? 2 : 0) {
            case 0: counts.0 += 1
            case 1: counts.1 += 1
            case 2: counts.2 += 1
            default: counts.3 += 1
            }
        }
        let starts = (lower, lower + counts.0, lower + counts.0 + counts.1, lower + counts.0 + counts.1 + counts.2)
        var cursors = starts
        for slot in lower..<upper {
            let body = order[slot]
            switch (x[body] >= midX ? 1 : 0) + (y[body] >= midY ? 2 : 0) {
            case 0: scratch[cursors.0] = body; cursors.0 += 1
            case 1: scratch[cursors.1] = body; cursors.1 += 1
            case 2: scratch[cursors.2] = body; cursors.2 += 1
            default: scratch[cursors.3] = body; cursors.3 += 1
            }
        }
        for slot in lower..<upper {
            order[slot] = scratch[slot]
        }

        let first = cells.count
        cells[cell].firstChild = Int32(first)
        cells.append(Cell())
        cells.append(Cell())
        cells.append(Cell())
        cells.append(Cell())
        let bounds = [(starts.0, starts.1), (starts.1, starts.2), (starts.2, starts.3), (starts.3, upper)]
        for quadrant in 0..<4 where bounds[quadrant].0 < bounds[quadrant].1 {
            build(into: &cells, cell: first + quadrant, lower: bounds[quadrant].0, upper: bounds[quadrant].1,
                  x0: quadrant & 1 == 1 ? midX : x0, y0: quadrant & 2 == 2 ? midY : y0, size: half, depth: depth + 1,
                  x: x, y: y, charge: charge, order: order, scratch: scratch)
        }
    }
}
