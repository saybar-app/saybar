import SwiftUI

/// The mascot in one of its poses. Decorative: VoiceOver skips it, since the text beside it says
/// what matters.
struct Mascot: View {
    enum Pose {
        case idle
        case listening
        case done
        case asleep

        var imageName: String {
            switch self {
            case .idle: Tokens.Artwork.mascotIdle
            case .listening: Tokens.Artwork.mascotListening
            case .done: Tokens.Artwork.mascotDone
            case .asleep: Tokens.Artwork.mascotAsleep
            }
        }
    }

    let pose: Pose
    let size: CGFloat

    var body: some View {
        Image(pose.imageName)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
