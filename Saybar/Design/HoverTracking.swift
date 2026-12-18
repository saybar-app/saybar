import AppKit
import SwiftUI

extension View {
    /// Hover that works in panels of an app that is not active, unlike `onHover`.
    func onHoverAlways(_ action: @escaping (Bool) -> Void) -> some View {
        background(HoverTrackingView(onChange: action))
    }
}

private struct HoverTrackingView: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingView {
        let view = TrackingView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: TrackingView, context: Context) {
        view.onChange = onChange
    }

    final class TrackingView: NSView {
        var onChange: ((Bool) -> Void)?
        private var isInside = false

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self
            ))
        }

        override func mouseEntered(with event: NSEvent) {
            setInside(true)
        }

        override func mouseExited(with event: NSEvent) {
            setInside(false)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil { setInside(false) }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        private func setInside(_ inside: Bool) {
            guard inside != isInside else { return }
            isInside = inside
            onChange?(inside)
        }
    }
}
