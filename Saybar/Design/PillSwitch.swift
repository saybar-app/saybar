import SwiftUI

/// The switch's own coordinate space, where its options and thumb are measured.
nonisolated private let pillSwitchSpace = "pillSwitch"

/// Pill tabs on interactive glass with a marigold thumb, used for List / Graph.
/// When the choice changes, the thumb's leading edge in the direction of travel moves first and
/// the trailing edge follows, so it stretches across and settles like liquid.
struct PillSwitch<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let title: String
        var isEnabled = true
        var id: Value { value }
    }

    @Binding var selection: Value
    let options: [Option]
    /// Its own interactive glass when it sits on the scene; a plain track inside a glass card.
    var isGlass = true

    @State private var frames: [Value: CGRect] = [:]
    @State private var thumbLeading: CGFloat = 0
    @State private var thumbTrailing: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    var body: some View {
        HStack(spacing: Tokens.Metrics.pillSwitchInset) {
            ForEach(options) { option in
                let isSelected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .font(Tokens.Typography.control)
                        .foregroundStyle(isSelected ? Tokens.Palette.accentInk : Tokens.Palette.ink)
                        .padding(.horizontal, Tokens.Metrics.pillSwitchPadding)
                        .frame(height: Tokens.Metrics.pillSwitchHeight - 2 * Tokens.Metrics.pillSwitchInset)
                        .contentShape(Capsule())
                        .opacity(option.isEnabled ? 1 : Tokens.Metrics.disabledOpacity)
                }
                .buttonStyle(PressableStyle())
                .disabled(!option.isEnabled)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(pillSwitchSpace)) } action: { frame in
                    frames[option.value] = frame
                    if option.value == selection { placeThumb(on: frame) }
                }
            }
        }
        .padding(Tokens.Metrics.pillSwitchInset)
        .background(alignment: .leading) {
            Capsule()
                .fill(Tokens.Palette.accent)
                .frame(width: max(0, thumbTrailing - thumbLeading), height: Tokens.Metrics.pillSwitchHeight - 2 * Tokens.Metrics.pillSwitchInset)
                .offset(x: thumbLeading)
        }
        .coordinateSpace(.named(pillSwitchSpace))
        .modifier(PillTrack(isGlass: isGlass))
        .onChange(of: selection) { _, new in
            moveThumb(to: new)
        }
    }

    private func placeThumb(on frame: CGRect) {
        thumbLeading = frame.minX
        thumbTrailing = frame.maxX
    }

    private func moveThumb(to value: Value) {
        guard let target = frames[value] else { return }
        if reduceMotion {
            withAnimation(Tokens.Motion.fade) { placeThumb(on: target) }
            return
        }
        let movingRight = target.minX > thumbLeading
        withAnimation(movingRight ? Tokens.Motion.liquidLead : Tokens.Motion.liquidFollow) {
            thumbTrailing = target.maxX
        }
        withAnimation(movingRight ? Tokens.Motion.liquidFollow : Tokens.Motion.liquidLead) {
            thumbLeading = target.minX
        }
    }
}

private struct PillTrack: ViewModifier {
    let isGlass: Bool

    func body(content: Content) -> some View {
        if isGlass {
            content.glassSurface(Capsule(), interactive: true)
        } else {
            content.background(Capsule().fill(Tokens.Palette.badgeFill))
        }
    }
}
