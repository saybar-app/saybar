import Foundation
import Observation

/// Where the welcome window is: what the app does, the microphone, then trying it.
@Observable
final class WelcomeModel {
    enum Step: Int, CaseIterable {
        case intro
        case microphone
        case tryIt
    }

    var step: Step = .intro
    var microphone = MicrophoneAccess.status
    /// The first note saved while "Try it" is showing.
    var savedNote: Note?

    var isLastStep: Bool { step == .tryIt }

    func next() {
        guard let following = Step(rawValue: step.rawValue + 1) else { return }
        step = following
    }

    func back() {
        guard let previous = Step(rawValue: step.rawValue - 1) else { return }
        step = previous
    }

    func askForMicrophone() async {
        if microphone == .undetermined {
            _ = await MicrophoneAccess.request()
        }
        microphone = MicrophoneAccess.status
    }
}
