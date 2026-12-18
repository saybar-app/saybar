import AppKit
import SwiftUI

/// Settings › Data: where notes live, export them all as Markdown, or erase everything.
struct DataSettings: View {
    let store: NoteStore

    @State private var exportResult: String?
    @State private var isConfirmingErase = false
    @State private var eraseError: String?

    var body: some View {
        SettingsCard(title: Strings.Settings.notesSection) {
            SettingsHint(text: Strings.Settings.notesStoredHint)
            Text(store.location.path(percentEncoded: false).replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                .font(Tokens.Typography.caption)
                .foregroundStyle(Tokens.Palette.ink)
                .textSelection(.enabled)
            HStack(spacing: Tokens.Metrics.unit * 2) {
                SettingsButton(title: Strings.Settings.showInFinder, systemImage: "folder") {
                    NSWorkspace.shared.activateFileViewerSelecting([store.location])
                }
                SettingsButton(title: Strings.Settings.exportAll, systemImage: "square.and.arrow.up") { export() }
            }
            if let exportResult {
                SettingsHint(text: exportResult)
            }
        }
        SettingsCard(title: Strings.Settings.eraseSection) {
            SettingsHint(text: Strings.Settings.eraseHint)
            SettingsButton(title: Strings.Settings.eraseEverything, systemImage: "trash", isDestructive: true) {
                isConfirmingErase = true
            }
            if let eraseError {
                SettingsHint(text: eraseError)
            }
        }
        .confirmationDialog(Strings.Settings.eraseTitle, isPresented: $isConfirmingErase) {
            Button(Strings.Settings.eraseAction, role: .destructive) { erase() }
        } message: {
            Text(Strings.Settings.eraseHint + " " + Strings.Notes.cannotBeUndone)
        }
    }

    private func export() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = Strings.Settings.exportPrompt
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        do {
            let result = try NoteExport.exportAll(from: store, into: folder)
            exportResult = Strings.Settings.exported(result.count)
            NSWorkspace.shared.activateFileViewerSelecting([result.folder])
        } catch {
            exportResult = Strings.Settings.exportFailed
        }
    }

    private func erase() {
        do {
            try store.eraseEverything()
            eraseError = nil
        } catch {
            eraseError = Strings.Settings.eraseFailed
        }
    }
}
