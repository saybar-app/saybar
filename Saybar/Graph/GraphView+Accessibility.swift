import AppKit

/// VoiceOver for the graph: each category and note is its own element with a spoken label, in
/// the same place on screen as its dot, and pressing it does what a click does (open the note,
/// or filter to the category). Built when VoiceOver asks, so it costs nothing otherwise.
extension GraphView {
    override func accessibilityChildren() -> [Any]? {
        guard positions.count == data.nodes.count else { return [] }
        return data.nodes.indices.map { index in
            let element = GraphAccessibilityNode()
            element.setAccessibilityParent(self)
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(accessibilityLabel(for: index))
            let centre = viewPoint(positions[index])
            let reach = max(radius(index) * zoom, Tokens.Metrics.graphHitSlop)
            element.setAccessibilityFrameInParentSpace(CGRect(x: centre.x - reach, y: centre.y - reach, width: 2 * reach, height: 2 * reach))
            element.press = { [weak self] in
                guard let self else { return }
                if let id = self.noteID(index) {
                    self.actions?.selectNote(id)
                } else if let id = self.categoryID(index) {
                    self.actions?.selectCategory(id)
                }
            }
            return element
        }
    }

    private func accessibilityLabel(for index: Int) -> String {
        switch data.nodes[index].kind {
        case .category(let name, _, let count):
            return Strings.Notes.pageLabel(name, count: count)
        case .note:
            let title = noteID(index).flatMap { actions?.noteTitle($0) } ?? ""
            let hub = adjacency[index].first { data.nodes[$0].isCategory }
            if let hub, case .category(let name, _, _) = data.nodes[hub].kind {
                return Strings.Notes.graphNoteLabel(title, category: name)
            }
            return Strings.Notes.graphNoteLabel(title, category: Strings.Toast.inbox)
        }
    }
}

/// One dot in the graph, as VoiceOver sees it. AppKit asks for presses on the main thread.
nonisolated final class GraphAccessibilityNode: NSAccessibilityElement {
    nonisolated(unsafe) var press: (@MainActor () -> Void)?

    override func accessibilityPerformPress() -> Bool {
        guard let press else { return false }
        MainActor.assumeIsolated { press() }
        return true
    }
}
