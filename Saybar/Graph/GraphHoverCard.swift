import AppKit
import SwiftUI

/// The small glass card beside a hovered note with its first line.
struct GraphHoverCard: View {
    let title: String

    var body: some View {
        Text(title)
            .font(Tokens.Typography.control)
            .foregroundStyle(Tokens.Palette.ink)
            .lineLimit(2)
            .padding(.horizontal, Tokens.Metrics.relatedCardPadding + Tokens.Metrics.unit)
            .padding(.vertical, Tokens.Metrics.relatedCardPadding)
            .frame(maxWidth: Tokens.Metrics.graphHoverCardMaxWidth, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .glassSurface(RoundedRectangle(cornerRadius: Tokens.Metrics.graphHoverCardRadius, style: .continuous))
    }
}

/// Hosts the hover card inside the graph view and keeps it beside its note.
final class GraphHoverCardHost {
    private var hosting: NSHostingView<GraphHoverCard>?
    var anchor: CGPoint?
    var anchorRadius: CGFloat = 0

    func show(_ title: String, in view: NSView) {
        if let hosting {
            hosting.rootView = GraphHoverCard(title: title)
        } else {
            let hosting = NSHostingView(rootView: GraphHoverCard(title: title))
            hosting.alphaValue = 0
            view.addSubview(hosting)
            self.hosting = hosting
        }
        // Measured at its widest, so a title that wraps gets its full height.
        let limit = NSSize(width: Tokens.Metrics.graphHoverCardMaxWidth, height: .greatestFiniteMagnitude)
        hosting?.setFrameSize(NSHostingController(rootView: GraphHoverCard(title: title)).sizeThatFits(in: limit))
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Tokens.Motion.graphHoverGrow
            hosting?.animator().alphaValue = 1
        }
    }

    func hide() {
        anchor = nil
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Tokens.Motion.graphHoverGrow
            hosting?.animator().alphaValue = 0
        }
    }

    /// Above and to the right of the note, flipped to stay inside the view.
    func place(beside point: CGPoint, clearance: CGFloat, within bounds: CGRect) {
        guard let hosting else { return }
        let size = hosting.frame.size
        var origin = CGPoint(x: point.x + clearance, y: point.y + clearance)
        if origin.x + size.width > bounds.maxX { origin.x = point.x - clearance - size.width }
        if origin.y + size.height > bounds.maxY { origin.y = point.y - clearance - size.height }
        hosting.setFrameOrigin(CGPoint(x: max(bounds.minX, origin.x), y: max(bounds.minY, origin.y)))
    }
}
