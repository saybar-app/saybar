import SwiftUI

/// The `surface` token: system glass in the given shape (solid under Reduce Transparency),
/// content clipped to it, one soft shadow.
struct FloatingSurface<S: Shape>: ViewModifier {
    let shape: S
    var isInteractive = false

    func body(content: Content) -> some View {
        content
            .clipShape(shape)
            .glassSurface(shape, interactive: isInteractive)
            .shadow(color: Tokens.Palette.floatingShadow, radius: Tokens.Metrics.shadowRadius, y: Tokens.Metrics.shadowY)
    }
}

extension View {
    func floatingSurface<S: Shape>(_ shape: S) -> some View {
        modifier(FloatingSurface(shape: shape))
    }

    func floatingSurface(interactive: Bool = false) -> some View {
        modifier(FloatingSurface(shape: RoundedRectangle(cornerRadius: Tokens.Metrics.floatingRadius, style: .continuous), isInteractive: interactive))
    }
}
