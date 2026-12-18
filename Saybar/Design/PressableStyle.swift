import SwiftUI

/// Every pressable thing: hover lifts it a point and lays a faint fill in
/// `hoverShape`, press scales it down, release springs back. Under Reduce Motion only the fill
/// changes.
struct PressableStyle<S: Shape>: ButtonStyle {
    var hoverShape: S
    var pressedScale = Tokens.Motion.pressScale
    /// For floating panels (toast, picker) that are used while another app is active, where
    /// SwiftUI's own hover doesn't fire.
    var tracksHoverWhenInactive = false

    func makeBody(configuration: Configuration) -> some View {
        PressableBody(configuration: configuration, hoverShape: hoverShape, pressedScale: pressedScale, tracksHoverWhenInactive: tracksHoverWhenInactive)
    }
}

extension PressableStyle where S == Capsule {
    init(tracksHoverWhenInactive: Bool = false) {
        self.init(hoverShape: Capsule(), tracksHoverWhenInactive: tracksHoverWhenInactive)
    }
}

private struct PressableBody<S: Shape>: View {
    let configuration: ButtonStyleConfiguration
    let hoverShape: S
    let pressedScale: CGFloat
    let tracksHoverWhenInactive: Bool

    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let hovered = isHovered && isEnabled
        configuration.label
            .background(hoverShape.fill(hovered ? Tokens.Palette.hoverFill : .clear))
            .offset(y: hovered && !reduceMotion ? -Tokens.Motion.hoverLift : 0)
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1)
            .animation(reduceMotion ? Tokens.Motion.fade : Tokens.Motion.press, value: configuration.isPressed)
            .animation(Tokens.Motion.hover, value: hovered)
            .modifier(HoverTracker(always: tracksHoverWhenInactive) { isHovered = $0 })
    }
}

/// SwiftUI's hover, or the always-on kind for panels of an inactive app.
private struct HoverTracker: ViewModifier {
    let always: Bool
    let onChange: (Bool) -> Void

    func body(content: Content) -> some View {
        if always {
            content.onHoverAlways(onChange)
        } else {
            content.onHover(perform: onChange)
        }
    }
}
