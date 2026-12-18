#if DEBUG
import AppKit
import ScreenCaptureKit
import os

/// Debug only: screenshots of the Notes window in set states, light and dark. An app may capture
/// its own windows without the Screen Recording permission (`SCShareableContent.currentProcess`).
enum WindowShots {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "WindowShots")

    struct Stage {
        let name: String
        let apply: (NotesModel) -> Void
    }

    static let stages: [Stage] = [
        Stage(name: "list") { model in
            model.mode = .list
            model.scope = .allNotes
        },
        Stage(name: "category-detail") { model in
            model.mode = .list
            if let busiest = model.categories.max(by: { model.count(.category($0.id)) < model.count(.category($1.id)) }) {
                model.scope = .category(busiest.id)
            }
            model.selectedNoteID = model.visibleNotes.first?.id
        },
        Stage(name: "graph") { model in
            model.mode = .graph
            model.scope = .allNotes
            model.showsAllSuggestions = false
        },
        Stage(name: "graph-selected") { model in
            model.mode = .graph
            model.scope = .allNotes
            // The note with the most links, so its neighbourhood shows.
            model.selectedNoteID = model.notes.max { model.related(to: $0.id).count < model.related(to: $1.id).count }?.id
        },
        Stage(name: "graph-hover") { model in
            model.mode = .graph
            model.scope = .allNotes
            model.selectedNoteID = nil
        },
        Stage(name: "graph-all-suggestions") { model in
            model.mode = .graph
            model.scope = .allNotes
            model.selectedNoteID = nil
            model.showsAllSuggestions = true
        },
        Stage(name: "deleted") { model in
            model.mode = .list
            model.scope = .recentlyDeleted
        },
        Stage(name: "no-matches") { model in
            model.mode = .list
            model.scope = .allNotes
            model.searchText = "zzqx"
        },
    ]

    static func run(notesWindow: NotesWindowController, into directory: URL) async {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (scheme, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            for stage in stages {
                _ = notesWindow.debugStage { $0.searchText = ""; $0.showsAllSuggestions = false }
                guard let window = notesWindow.debugStage(stage.apply) else { continue }
                try? await Task.sleep(for: .seconds(2.5))
                if stage.name == "graph-hover", let graph = Self.graphView(in: window.contentView) {
                    graph.debugHoverBusiestNote()
                    try? await Task.sleep(for: .seconds(0.5))
                }
                window.makeFirstResponder(nil)   // no focus ring on the search field in the picture
                do {
                    try await capture(window, to: directory.appending(path: "\(stage.name)-\(scheme).png"))
                } catch {
                    log.error("Capture failed: \(String(describing: error), privacy: .public)")
                }
            }
        }
        if UserDefaults.standard.bool(forKey: "SaybarDebugSceneAlwaysDrift"), let window = notesWindow.debugStage(stages[0].apply) {
            // Two frames 8 s apart show whether the scene is drifting.
            for name in ["drift-a", "drift-b"] {
                try? await Task.sleep(for: .seconds(name == "drift-a" ? 2.5 : 8))
                try? await capture(window, to: directory.appending(path: "\(name).png"))
            }
        }
        NSApp.appearance = nil
        FileManager.default.createFile(atPath: directory.appending(path: "done").path(), contents: nil)
    }

    static func graphView(in view: NSView?) -> GraphView? {
        guard let view else { return nil }
        if let graph = view as? GraphView { return graph }
        return view.subviews.lazy.compactMap { graphView(in: $0) }.first
    }

    static func capture(_ window: NSWindow, to url: URL) async throws {
        let content = try await SCShareableContent.currentProcess
        guard let shareable = content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else {
            log.error("Window not offered for capture")
            return
        }
        let filter = SCContentFilter(desktopIndependentWindow: shareable)
        let configuration = SCStreamConfiguration()
        configuration.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
        configuration.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        try data?.write(to: url)
    }
}
#endif
