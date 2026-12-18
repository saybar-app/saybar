#if DEBUG
import AppKit
import QuartzCore

/// Debug only: scrolls the notes list one display frame at a time and records when each frame
/// arrives. A frame that arrives more than 1.5 refreshes after the last one was dropped because
/// the main thread was busy.
final class ListScrollBenchmark: NSObject {
    private static var running: ListScrollBenchmark?

    private let scrollView: NSScrollView
    private let output: URL
    private var link: CADisplayLink?
    private var stamps: [CFTimeInterval] = []
    private var refresh: CFTimeInterval = 1.0 / 60
    private var direction: CGFloat = 1
    private let step: CGFloat = 14
    private let frameCount = 720

    private init(scrollView: NSScrollView, output: URL) {
        self.scrollView = scrollView
        self.output = output
    }

    static func run(in window: NSWindow, output: URL) {
        // The notes list is the scroll view with the tallest content (the sidebar's is short).
        let candidates = scrollViews(in: window.contentView)
        guard let list = candidates.max(by: { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }) else { return }
        let benchmark = ListScrollBenchmark(scrollView: list, output: output)
        running = benchmark
        benchmark.link = list.displayLink(target: benchmark, selector: #selector(tick(_:)))
        benchmark.link?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        stamps.append(link.timestamp)
        refresh = link.duration
        let clip = scrollView.contentView
        let maxY = max(0, (scrollView.documentView?.frame.height ?? 0) - clip.bounds.height)
        var y = clip.bounds.origin.y + step * direction
        if y >= maxY || y <= 0 {
            direction *= -1
            y = min(max(y, 0), maxY)
        }
        clip.scroll(to: NSPoint(x: clip.bounds.origin.x, y: y))
        scrollView.reflectScrolledClipView(clip)
        if stamps.count >= frameCount { finish() }
    }

    private func finish() {
        link?.invalidate()
        link = nil
        let intervals = zip(stamps.dropFirst(), stamps).map { $0 - $1 }
        let dropped = intervals.filter { $0 > refresh * 1.5 }.count
        let sorted = intervals.sorted()
        let elapsed = (stamps.last ?? 0) - (stamps.first ?? 0)
        let result: [String: Any] = [
            "frames": stamps.count,
            "refreshHz": (1 / refresh).rounded(),
            "framesPerSecond": elapsed > 0 ? Double(stamps.count - 1) / elapsed : 0,
            "droppedFrames": dropped,
            "p95FrameMs": sorted.isEmpty ? 0 : sorted[Int(Double(sorted.count - 1) * 0.95)] * 1_000,
            "worstFrameMs": (sorted.last ?? 0) * 1_000,
            "documentHeight": scrollView.documentView?.frame.height ?? 0,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: output)
        }
        Self.running = nil
    }

    private static func scrollViews(in view: NSView?) -> [NSScrollView] {
        guard let view else { return [] }
        return (view as? NSScrollView).map { [$0] } ?? [] + view.subviews.flatMap { scrollViews(in: $0) }
    }
}
#endif
