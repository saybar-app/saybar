#if DEBUG
import AppKit
import QuartzCore

/// Debug only: pans and zooms the graph one display frame at a time, with the idle drift running,
/// and records when each frame arrives.
final class GraphPanBenchmark: NSObject {
    private static var running: GraphPanBenchmark?

    private let view: GraphView
    private let output: URL
    private var link: CADisplayLink?
    private var stamps: [CFTimeInterval] = []
    private var refresh: CFTimeInterval = 1.0 / 60
    private let frameCount = 600

    private init(view: GraphView, output: URL) {
        self.view = view
        self.output = output
    }

    static func run(on view: GraphView, output: URL) {
        let benchmark = GraphPanBenchmark(view: view, output: output)
        running = benchmark
        view.debugForceDrift()
        benchmark.link = view.displayLink(target: benchmark, selector: #selector(tick(_:)))
        benchmark.link?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        stamps.append(link.timestamp)
        refresh = link.duration
        let phase = Double(stamps.count) / 120 * .pi
        view.zoom(by: 1 + 0.006 * sin(phase), around: CGPoint(x: view.bounds.midX + 2 * cos(phase) * 60, y: view.bounds.midY))
        if stamps.count >= frameCount { finish() }
    }

    private func finish() {
        link?.invalidate()
        let intervals = zip(stamps.dropFirst(), stamps).map { $0 - $1 }
        let elapsed = (stamps.last ?? 0) - (stamps.first ?? 0)
        let result: [String: Any] = [
            "frames": stamps.count,
            "refreshHz": (1 / refresh).rounded(),
            "framesPerSecond": elapsed > 0 ? Double(stamps.count - 1) / elapsed : 0,
            "droppedFrames": intervals.filter { $0 > refresh * 1.5 }.count,
            "worstFrameMs": (intervals.max() ?? 0) * 1_000,
            "nodes": view.data.nodes.count,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: output)
        }
        Self.running = nil
    }
}

extension GraphView {
    /// Hovers the note with the most links, for screenshots.
    func debugHoverBusiestNote() {
        let notes = data.nodes.indices.filter { !data.nodes[$0].isCategory }
        if let busiest = notes.max(by: { adjacency[$0].count < adjacency[$1].count }) { updateHover(busiest) }
    }

    /// Turns the idle drift on whatever the window's state, for the benchmark.
    func debugForceDrift() {
        hasEntered = true
        forceDriftForDebug = true
        updateDrift()
    }
}
#endif
