import SwiftUI

/// System Liquid Glass in a shape, with a solid fallback under Reduce
/// Transparency and an edge under Increase Contrast. Glass never sits on glass.
struct GlassSurface<S: Shape>: ViewModifier {
    let shape: S
    var isInteractive = false

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        if reduceTransparency || contrast == .increased {
            content
                .background(shape.fill(Tokens.Palette.surfaceSolid))
                .overlay {
                    if contrast == .increased {
                        shape.stroke(Tokens.Palette.highContrastEdge, lineWidth: Tokens.Metrics.dashedLineWidth)
                    }
                }
        } else {
            content.glassEffect(isInteractive ? .regular.interactive() : .regular, in: shape)
        }
    }
}

extension View {
    func glassSurface<S: Shape>(_ shape: S, interactive: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, isInteractive: interactive))
    }
}
