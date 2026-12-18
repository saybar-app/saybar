import SwiftUI

/// Up to three toasts. In the bottom corners they stack upward with the newest at the bottom;
/// in the top corner the stack mirrors, newest at the top.
struct ToastStackView: View {
    let center: ToastCenter
    let position: ToastPosition
    let onHeightChange: (CGFloat) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Tokens.Metrics.toastSpacing) {
            ForEach(ordered) { item in
                ToastView(item: item, center: center, edge: position.isLeading ? .leading : .trailing)
                    .transition(transition)
            }
        }
        .padding(.leading, position.isLeading ? Tokens.Metrics.toastEdgeInset : Tokens.Metrics.shadowMargin)
        .padding(.trailing, position.isLeading ? Tokens.Metrics.shadowMargin : Tokens.Metrics.toastEdgeInset)
        .padding(.top, position.isBottom ? Tokens.Metrics.shadowMargin : Tokens.Metrics.toastEdgeInset)
        .padding(.bottom, position.isBottom ? Tokens.Metrics.toastEdgeInset : Tokens.Metrics.shadowMargin)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeightChange($0) }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: position.isBottom ? .bottom : .top)
        .animation(reduceMotion ? Tokens.Motion.fade : Tokens.Motion.settle, value: center.toasts.map(\.id))
    }

    private var ordered: [ToastItem] {
        position.isBottom ? center.toasts : center.toasts.reversed()
    }

    /// Enter: rise and fade in with a slight spring. Leave: fade and drop. Fades only with Reduce Motion.
    private var transition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let travel = position.isBottom ? Tokens.Motion.riseDistance : -Tokens.Motion.riseDistance
        return .asymmetric(
            insertion: .offset(y: travel).combined(with: .opacity).animation(Tokens.Motion.enter),
            removal: .offset(y: travel).combined(with: .opacity).animation(Tokens.Motion.leave)
        )
    }
}
