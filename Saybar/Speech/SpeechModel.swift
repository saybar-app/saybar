import Foundation
import Observation
import Speech
import os

/// Apple's on-device speech model for the chosen English locale: whether it is installed, and
/// downloading it through macOS when it is not.
@Observable
final class SpeechModel {
    enum State: Equatable {
        case unknown
        case ready
        case needsDownload
        case downloading(Double)
        case failed
        case unsupported
    }

    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Saybar", category: "SpeechModel")
    private static let progressInterval: Duration = .milliseconds(250)

    private(set) var state: State = .unknown
    private(set) var locale = SpeechLocale.fallback

    /// Called on the main actor whenever `state` changes.
    @ObservationIgnored var onStateChange: ((State) -> Void)?
    @ObservationIgnored private var downloadTask: Task<Void, Never>?

    var isReady: Bool { state == .ready }

    func makeTranscriber() -> SpeechTranscriber {
        SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
    }

    func refresh() async {
        locale = await SpeechLocale.resolve()
        guard SpeechTranscriber.isAvailable else {
            update(.unsupported)
            return
        }
        switch await AssetInventory.status(forModules: [makeTranscriber()]) {
        case .installed:
            update(.ready)
        case .supported, .downloading:
            if downloadTask == nil { update(.needsDownload) }
        case .unsupported:
            update(.unsupported)
        @unknown default:
            update(.unsupported)
        }
        Self.log.info("Speech model for \(self.locale.identifier): \(String(describing: self.state))")
    }

    /// Starts the download if one is not already running. Retries after a failure.
    func startDownload() {
        guard downloadTask == nil, state != .ready, state != .unsupported else { return }
        downloadTask = Task { [weak self] in
            await self?.download()
            self?.downloadTask = nil
        }
    }

    /// Waits until the model is installed, downloading it if needed. Returns whether it is ready.
    func ensureInstalled() async -> Bool {
        if state == .unknown { await refresh() }
        guard state != .ready else { return true }
        startDownload()
        await downloadTask?.value
        return state == .ready
    }

    private func download() async {
        if state == .unknown || state == .failed { await refresh() }
        guard state != .ready, state != .unsupported else { return }
        do {
            guard let request = try await AssetInventory.assetInstallationRequest(supporting: [makeTranscriber()]) else {
                update(.ready)
                return
            }
            update(.downloading(0))
            let progress = request.progress
            let watcher = Task { [weak self] in
                while !Task.isCancelled {
                    self?.update(.downloading(progress.fractionCompleted))
                    try? await Task.sleep(for: Self.progressInterval)
                }
            }
            defer { watcher.cancel() }
            try await request.downloadAndInstall()
            watcher.cancel()
            Self.log.info("Speech model installed for \(self.locale.identifier) (\(progress.totalUnitCount) units)")
            update(.ready)
        } catch {
            Self.log.error("Speech model download failed: \(String(describing: error))")
            update(.failed)
        }
    }

    private func update(_ newState: State) {
        guard newState != state else { return }
        state = newState
        onStateChange?(newState)
    }
}
