#if DEBUG
import AppKit
import QuartzCore

/// Debug only: opens a note for the first time after launch and records every display frame of
/// the detail card's arrival, then films a second opening. Late frames show up as jitter.
enum TransitionProbe {
    static func run(notesWindow: NotesWindowController, into directory: URL) async {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let window = notesWindow.debugStage({ model in
            model.mode = .list
            model.scope = .inbox
            model.selectedNoteID = nil
        }) else { return }
        try? await Task.sleep(for: .seconds(2.5))

        // First opening: frame timings only, so capturing doesn't disturb them.
        let recorder = FrameRecorder(view: window.contentView!)
        recorder.start()
        _ = notesWindow.debugStage { $0.selectedNoteID = $0.visibleNotes.first?.id }
        try? await Task.sleep(for: .seconds(0.8))
        var result = recorder.stop()

        // Second opening: a filmstrip.
        _ = notesWindow.debugStage { $0.selectedNoteID = nil }
        try? await Task.sleep(for: .seconds(1))
        _ = notesWindow.debugStage { $0.selectedNoteID = $0.visibleNotes.first?.id }
        let start = Date.now
        var index = 0
        while Date.now.timeIntervalSince(start) < 0.6 {
            try? await WindowShots.capture(window, to: directory.appending(path: String(format: "film-%02d.png", index)))
            index += 1
        }
        result["filmFrames"] = Double(index)

        // The graph's entrance: hubs fade in, then notes bloom outward.
        _ = notesWindow.debugStage { $0.selectedNoteID = nil; $0.scope = .allNotes }
        try? await Task.sleep(for: .seconds(1))
        _ = notesWindow.debugStage { $0.mode = .graph }
        let entrance = Date.now
        index = 0
        while Date.now.timeIntervalSince(entrance) < 0.7 {
            try? await WindowShots.capture(window, to: directory.appending(path: String(format: "graph-film-%02d.png", index)))
            index += 1
        }
        _ = notesWindow.debugStage { $0.mode = .list }
        if let data = try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: directory.appending(path: "transition.json"))
        }
    }
}

/// Records display-link timestamps; a gap over 1.5 refreshes is a dropped frame.
private final class FrameRecorder: NSObject {
    private let view: NSView
    private var link: CADisplayLink?
    private var stamps: [CFTimeInterval] = []
    private var refresh: CFTimeInterval = 1.0 / 60

    init(view: NSView) {
        self.view = view
    }

    func start() {
        link = view.displayLink(target: self, selector: #selector(tick(_:)))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        stamps.append(link.timestamp)
        refresh = link.duration
    }

    func stop() -> [String: Double] {
        link?.invalidate()
        let intervals = zip(stamps.dropFirst(), stamps).map { $0 - $1 }
        return [
            "frames": Double(stamps.count),
            "refreshHz": (1 / refresh).rounded(),
            "droppedFrames": Double(intervals.filter { $0 > refresh * 1.5 }.count),
            "worstFrameMs": (intervals.max() ?? 0) * 1_000,
        ]
    }
}
#endif
