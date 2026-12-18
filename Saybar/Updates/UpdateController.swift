import AppKit
import Observation
import Sparkle

/// App updates through Sparkle: the only network request the app makes (the update check).
/// Switched off until a feed address and the update-signing public key are set in
/// Support/Distribution.xcconfig, so a build from source never checks anywhere it shouldn't.
@Observable
final class UpdateController: NSObject, SPUStandardUserDriverDelegate {
    @ObservationIgnored private var controller: SPUStandardUpdaterController?

    /// Mirrors Sparkle's own setting, so Settings can show and change it.
    var checksAutomatically = false {
        didSet {
            guard controller?.updater.automaticallyChecksForUpdates != checksAutomatically else { return }
            controller?.updater.automaticallyChecksForUpdates = checksAutomatically
        }
    }

    var isAvailable: Bool { controller != nil }

    override init() {
        super.init()
        guard Self.isConfigured else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        checksAutomatically = controller?.updater.automaticallyChecksForUpdates ?? false
    }

    func checkForUpdates() {
        NSApp.activate()
        controller?.checkForUpdates(nil)
    }

    /// Both the feed and the public key have to be in Info.plist.
    static var isConfigured: Bool {
        let info = Bundle.main.infoDictionary ?? [:]
        return ["SUFeedURL", "SUPublicEDKey"].allSatisfy { !((info[$0] as? String) ?? "").isEmpty }
    }

    // MARK: SPUStandardUserDriverDelegate

    /// A menu-bar app has no Dock icon to bring forward, so a scheduled update is shown quietly
    /// rather than stealing focus.
    var supportsGentleScheduledUpdateReminders: Bool { true }
}
