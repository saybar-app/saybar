import AppKit
import SwiftUI

/// macOS 26 lays a "hard" scroll pocket (a band and an edge) under the toolbar of each split
/// column, which cuts the scene off. No public setting removes it here: the
/// SwiftUI edge-effect modifiers and the split items' separator style were tried on 10 December
/// 2026. This hides the pocket by its class name whenever `token` changes; if a later macOS renames
/// it, the band simply returns. Toolbar items keep their own glass, so they stay legible.
struct ToolbarEdgeRemover: NSViewRepresentable {
    let token: String

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.setAccessibilityElement(false)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let frame = view.window?.contentView?.superview else { return }
            Self.hidePockets(in: frame)
        }
    }

    private static func hidePockets(in view: NSView) {
        if String(describing: type(of: view)) == "NSScrollPocket" {
            view.isHidden = true
            return
        }
        view.subviews.forEach(hidePockets)
    }
}
