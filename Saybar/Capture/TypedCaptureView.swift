import Observation
import SwiftUI

@Observable
final class TypedCaptureModel {
    var text = ""
    var textHeight = CaptureTextView.singleLineHeight
}

/// The typed capture field: a wide glass pill near the top of the screen.
struct TypedCaptureView: View {
    @Bindable var model: TypedCaptureModel
    let onSubmit: () -> Void
    let onCancel: () -> Void
    let onSizeChange: (CGSize) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private var verticalPadding: CGFloat {
        (Tokens.Metrics.capturePillHeight - CaptureTextView.singleLineHeight) / 2
    }

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Metrics.unit * 3) {
            ZStack(alignment: .topLeading) {
                if model.text.isEmpty {
                    Text(Strings.Capture.placeholder)
                        .font(Tokens.Typography.note)
                        .foregroundStyle(Tokens.Palette.inkQuiet)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                CaptureTextView(text: $model.text, height: $model.textHeight, onSubmit: onSubmit, onCancel: onCancel)
            }
            .frame(height: model.textHeight)

            Text(Strings.Capture.returnHint)
                .font(Tokens.Typography.caption)
                .foregroundStyle(Tokens.Palette.inkQuiet)
                .frame(height: CaptureTextView.singleLineHeight)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Tokens.Metrics.captureHorizontalPadding)
        .padding(.vertical, verticalPadding)
        .frame(width: Tokens.Metrics.captureFieldWidth)
        .floatingSurface(RoundedRectangle(cornerRadius: Tokens.Metrics.capturePillHeight / 2, style: .continuous))
        .scaleEffect(appeared || reduceMotion ? 1 : Tokens.Motion.captureEnterScale, anchor: .top)
        .opacity(appeared ? 1 : 0)
        .padding(Tokens.Metrics.shadowMargin)
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { onSizeChange($0) }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            withAnimation(reduceMotion ? Tokens.Motion.fade : Tokens.Motion.enter) { appeared = true }
        }
    }
}
