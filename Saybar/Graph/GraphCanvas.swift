import os
import SwiftUI

/// Puts the graph in the Notes window. Lays the graph out off the main actor, shows the starting
/// arrangement at once, then eases into the settled layout.
struct GraphCanvas: NSViewRepresentable {
    let model: NotesModel

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> GraphView {
        let view = GraphView(frame: .zero)
        view.actions = GraphView.Actions(
            selectNote: { [model] in model.selectedNoteID = $0 },
            selectCategory: { [model] in model.showCategory($0) },
            link: { [model] in model.linkNotes($0, $1) },
            confirmLink: { [model] in model.confirmLink(between: $0, and: $1) },
            removeLink: { [model] in model.removeLink(between: $0, and: $1) },
            noteTitle: { [model] in model.note($0).map { RelatedNotes.title(of: $0.text) } },
            hoverHub: { [model] in model.playSound?(.hubHover) }
        )
        return view
    }

    func updateNSView(_ view: GraphView, context: Context) {
        context.coordinator.show(model.graphData, in: view, model: model)
        view.setSelectedNote(model.selectedNoteID)
        view.setShowsAllSuggestions(model.showsAllSuggestions)
    }

    final class Coordinator {
        private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "Graph")

        private var shown: GraphData?
        private var task: Task<Void, Never>?

        func show(_ data: GraphData, in view: GraphView, model: NotesModel) {
            guard data != shown else { return }
            shown = data
            let plan = GraphLayoutPlanner.plan(for: data, cached: model.graphPositions)
            view.apply(data, positions: plan.start, animated: false)
            task?.cancel()
            guard !plan.isUnchanged else { return }
            task = Task { [weak view] in
                let started = Date.now
                let settled = await Task.detached(priority: .userInitiated) { GraphLayoutPlanner.settle(plan) }.value
                guard !Task.isCancelled, let view else { return }
                let elapsed = Date.now.timeIntervalSince(started) * 1000
                Self.log.info("Laid out \(data.nodes.count) nodes and \(data.edges.count) edges in \(Int(elapsed)) ms")
                model.rememberGraphPositions(settled, for: data)
                view.apply(data, positions: settled, animated: true)
                #if DEBUG
                GraphCanvas.debugLayoutFinished?(view, elapsed)
                #endif
            }
        }
    }

    #if DEBUG
    /// Called after each layout settles, with the time it took. Used by the debug benchmark.
    static var debugLayoutFinished: ((GraphView, Double) -> Void)?
    #endif
}
