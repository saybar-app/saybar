#if DEBUG
import AppKit
import SwiftUI

/// Debug-build launch arguments for checking the app without driving it by hand:
///   -SaybarDebugCapture "text"        save a typed note as if it had been typed
///   -SaybarDebugCaptureCount N        repeat that capture N times, 0.4 s apart (checks stacking)
///   -SaybarDebugOpenTyped YES         open the typed capture field
///   -SaybarDebugSnapshotDir <path>    render the toast and capture field to PNGs (light and dark)
///   -SaybarDebugVoiceFile <path>      play an audio file through the voice pipeline as if spoken,
///                                     downloading the speech model first if needed
///   -SaybarDebugVoiceResult <path>    where to write {"text", "latencyMs"} for the voice run
///   -SaybarDebugVoiceWords "a,b"      contextual words to give the analyzer for that run
///   -SaybarDebugSortEval <path>       sort and link a JSON list of notes in a temporary in-memory
///                                     store (never the real one). Items are strings,
///                                     {"text": …, "refileTo": "Category"} to simulate a correction, or
///                                     {"text": …, "seedIn": "Category"} to file a note without sorting.
///   -SaybarDebugSortResult <path>     where to write the evaluation
///   -forceSimilaritySorting YES       sort as if Apple Intelligence were off
///   -SaybarDebugOpenNotes YES         open the Notes window ("graph" opens it on the graph)
///   -SaybarDebugWindowShots <dir>     screenshot the Notes window in set states, light and dark
///   -SaybarDebugDemoNotes <json>      open the Notes window on a temporary store of invented notes;
///                                     with -SaybarDebugWindowShots, that window is the one shot
///   -SaybarDebugPanelShots <dir>      screenshot a toast (never saved), the capture pill as it opens
///                                     and closes, and Settings, light and dark
///   -SaybarDebugTransitionProbe <d>   time the first opening of a note's detail card, then film one
///   -SaybarDebugSceneAlwaysDrift YES  keep the scene moving even when the window isn't key
///   -SaybarDebugSceneStill YES        hold the scene still (for CPU comparisons)
///   -SaybarDebugEchoTest <audio>      play the file aloud while transcribing the microphone, with voice
///                                     processing off and then on
///   -SaybarDebugEchoResult <path>     where to write the echo test's results
///   -SaybarDebugGraphDemo <count>     open a graph of generated notes (temporary store)
///   -SaybarDebugGraphBenchmark <p>    time layout, redraw, hover and pan/zoom; write JSON to <p>
///   -SaybarDebugGraphPanBenchmark <p> with -SaybarDebugGraphBenchmark, then pan and zoom frame by
///                                     frame with the drift on; write frame timings to <p>
///   -SaybarDebugListBenchmark <p>     with -SaybarDebugGraphDemo, open the list instead and scroll it
///                                     frame by frame; write frame timings to <p>
enum DebugHooks {
    static func run(
        capture: CaptureCoordinator,
        typedCapture: TypedCaptureController,
        toastCenter: ToastCenter,
        speechModel: SpeechModel,
        voiceCapture: VoiceCaptureController,
        notesWindow: NotesWindowController,
        settingsWindow: SettingsWindowController,
        welcome: WelcomeWindowController? = nil
    ) {
        let defaults = UserDefaults.standard
        if let path = defaults.string(forKey: "SaybarDebugPanelShots") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                Task { await PanelShots.run(toastCenter: toastCenter, voiceCapture: voiceCapture, settings: settingsWindow, welcome: welcome, into: URL(filePath: path)) }
            }
        }
        if let path = defaults.string(forKey: "SaybarDebugEchoTest") {
            let resultURL = defaults.string(forKey: "SaybarDebugEchoResult").map { URL(filePath: $0) }
            Task {
                guard await speechModel.ensureInstalled() else { return }
                let runs = await EchoProbe.run(playing: URL(filePath: path), speechModel: speechModel)
                let rows = runs.map { run -> [String: Any] in
                    ["voiceProcessing": run.voiceProcessing, "text": run.text, "meanLevel": run.meanLevel, "peakLevel": run.peakLevel, "error": run.error ?? ""]
                }
                write(["runs": rows], to: resultURL)
            }
        }
        if defaults.integer(forKey: "SaybarDebugGraphDemo") > 0 {
            let count = defaults.integer(forKey: "SaybarDebugGraphDemo")
            let benchmark = defaults.string(forKey: "SaybarDebugGraphBenchmark").map { URL(filePath: $0) }
            let listBenchmark = defaults.string(forKey: "SaybarDebugListBenchmark").map { URL(filePath: $0) }
            let panBenchmark = defaults.string(forKey: "SaybarDebugGraphPanBenchmark").map { URL(filePath: $0) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                GraphDemo.open(noteCount: count, benchmarkURL: benchmark, listBenchmarkURL: listBenchmark, panBenchmarkURL: panBenchmark)
            }
        }
        if let path = defaults.string(forKey: "SaybarDebugTransitionProbe") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                Task { await TransitionProbe.run(notesWindow: notesWindow, into: URL(filePath: path)) }
            }
        }
        if let demo = defaults.string(forKey: "SaybarDebugDemoNotes") {
            let shots = defaults.string(forKey: "SaybarDebugWindowShots")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                Task {
                    guard let window = await DemoNotes.open(from: URL(filePath: demo)), let shots else { return }
                    try? await Task.sleep(for: .seconds(1.5))
                    await WindowShots.run(notesWindow: window, into: URL(filePath: shots))
                }
            }
        } else if let path = defaults.string(forKey: "SaybarDebugWindowShots") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                Task { await WindowShots.run(notesWindow: notesWindow, into: URL(filePath: path)) }
            }
        }
        if defaults.string(forKey: "SaybarDebugOpenNotes") == "graph" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { notesWindow.debugShowGraph() }
        } else if defaults.bool(forKey: "SaybarDebugOpenNotes") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { notesWindow.show() }
        }
        if let path = defaults.string(forKey: "SaybarDebugSortEval") {
            let resultURL = defaults.string(forKey: "SaybarDebugSortResult").map { URL(filePath: $0) }
            Task { await evaluateSorting(input: URL(filePath: path), output: resultURL) }
        }
        if let path = defaults.string(forKey: "SaybarDebugVoiceFile") {
            let resultURL = defaults.string(forKey: "SaybarDebugVoiceResult").map { URL(filePath: $0) }
            Task {
                guard await speechModel.ensureInstalled() else {
                    write(["error": "speech model not ready: \(speechModel.state)"], to: resultURL)
                    return
                }
                let words = defaults.string(forKey: "SaybarDebugVoiceWords")?.split(separator: ",").map(String.init) ?? []
                voiceCapture.debugRecord(fileURL: URL(filePath: path), contextualWords: words) { text, elapsed in
                    write(["text": text, "latencyMs": Int(elapsed * 1000), "locale": speechModel.locale.identifier], to: resultURL)
                }
            }
        }
        if let text = defaults.string(forKey: "SaybarDebugCapture") {
            let count = max(1, defaults.integer(forKey: "SaybarDebugCaptureCount"))
            for index in 0..<count {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + 0.4 * Double(index)) {
                    capture.saveTyped(count > 1 ? "\(text) \(index + 1)" : text)
                }
            }
        }
        if defaults.bool(forKey: "SaybarDebugOpenTyped") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                typedCapture.show()
            }
        }
        if let directory = defaults.string(forKey: "SaybarDebugSnapshotDir") {
            snapshot(to: URL(filePath: directory), center: toastCenter)
        }
    }

    private static func snapshot(to directory: URL, center: ToastCenter) {
        let sample = ToastItem(
            noteID: UUID(),
            text: "Buy a tripod for the camera before the trip, and check whether the old one fits in the carry-on bag",
            chip: .filed(Category(id: UUID(), name: "Shopping", colorIndex: 3, createdAt: .now, createdBy: .ai)),
            related: RelatedNote(noteID: UUID(), text: "Pack list for Lisbon", categoryName: "Travel"),
            timer: ToastTimer(duration: 5, start: .now.addingTimeInterval(-2))
        )
        var sorting = sample
        sorting.chip = .sorting
        sorting.related = nil
        sorting.text = "Call the dentist"

        let model = TypedCaptureModel()
        for scheme in [ColorScheme.light, .dark] {
            render(VStack(spacing: 8) {
                ToastView(item: sample, center: center, edge: .trailing)
                ToastView(item: sorting, center: center, edge: .trailing)
            }, scheme: scheme, to: directory.appending(path: "toast-\(scheme).png"))
            render(TypedCaptureView(model: model, onSubmit: {}, onCancel: {}, onSizeChange: { _ in }),
                   scheme: scheme, to: directory.appending(path: "capture-\(scheme).png"))
            if let store = try? NoteStore.inMemory() {
                let preferences = Preferences()
                let context = SettingsContext(
                    shortcuts: ShortcutManager(center: HotKeyCenter(), preferences: preferences),
                    speechModel: SpeechModel(),
                    store: store,
                    updates: UpdateController(),
                    showWelcome: {}
                )
                for tab in [SettingsView.Tab.general, .shortcuts, .toast, .ai, .data, .about] {
                    SettingsView.initialTab = tab
                    render(SettingsView(preferences: preferences, context: context), scheme: scheme, to: directory.appending(path: "settings-\(tab)-\(scheme).png"))
                }
                SettingsView.initialTab = .general
                for step in WelcomeModel.Step.allCases {
                    let model = WelcomeModel()
                    model.step = step
                    render(WelcomeView(model: model, speechModel: SpeechModel(), preferences: preferences, voiceShortcut: .voiceNote, typedShortcut: .typedNote, finish: {}),
                           scheme: scheme, to: directory.appending(path: "welcome-\(step)-\(scheme).png"))
                }
            }
            render(EmptyStateView(message: Strings.Notes.emptyAllNotes, shortcut: .voiceNote).frame(width: 520, height: 360),
                   scheme: scheme, to: directory.appending(path: "empty-\(scheme).png"))
            for (name, words) in [("short", "Book the train tickets"), ("long", "Remind me to work on the Lumen application before the demo on Friday morning")] {
                let pill = CapturePillModel()
                pill.reset(.listening(holdToTalk: false))
                var transcript = TranscriptAssembler()
                transcript.apply(words, isFinal: false)
                pill.transcript = transcript
                pill.isVisible = true
                render(CapturePillView(model: pill, speechModel: SpeechModel()), scheme: scheme, to: directory.appending(path: "pill-\(name)-\(scheme).png"))
            }
        }
    }

    private static func evaluateSorting(input: URL, output: URL?) async {
        guard let data = try? Data(contentsOf: input),
              let items = try? JSONSerialization.jsonObject(with: data) as? [Any],
              let store = try? NoteStore.inMemory() else {
            write(["error": "could not read \(input.path)"], to: output)
            return
        }
        let processor = NoteProcessor(store: store)
        var rows: [[String: Any]] = []
        for item in items {
            let fields = item as? [String: Any]
            let text = (item as? String) ?? (fields?["text"] as? String) ?? ""
            guard !text.isEmpty, let note = try? store.createNote(text: text, source: .typed) else { continue }
            if let seed = fields?["seedIn"] as? String, let category = try? store.createCategory(named: seed, createdBy: .user) {
                await processor.seed(note, in: category.id)
                continue
            }
            let outcome = await processor.process(note)
            var row: [String: Any] = [
                "text": text,
                "category": outcome.chip.name,
                "ms": outcome.sortMilliseconds,
                "appleIntelligence": outcome.usedAppleIntelligence,
            ]
            if let topic = outcome.topic { row["topic"] = topic }
            if let fit = outcome.fit { row["fit"] = fit.rawValue }
            if outcome.gated { row["gated"] = true }
            row["scores"] = outcome.categoryScores.mapValues { ($0 * 100).rounded() / 100 }
            if !outcome.secondary.isEmpty { row["alsoIn"] = outcome.secondary }
            if let created = outcome.createdCategory { row["newCategory"] = created }
            row["links"] = outcome.links.map { link -> [String: Any] in
                let other = ((try? store.note(id: link.noteID)) ?? nil)?.text ?? "?"
                return ["note": other, "score": (link.score * 1000).rounded() / 1000, "shared": link.sharedKeywords]
            }
            if let related = outcome.related { row["related"] = "\(related.text) in \(related.categoryName)" }
            if let target = fields?["refileTo"] as? String, let category = try? store.createCategory(named: target, createdBy: .user) {
                try? store.refile(noteID: note.id, to: category.id)
                row["refiledTo"] = target
            }
            rows.append(row)
        }
        let categories = ((try? store.categories()) ?? []).map(\.name)
        write(["categories": categories, "notes": rows], to: output)
    }

    private static func write(_ object: [String: Any], to url: URL?) {
        guard let url, let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted]) else { return }
        try? data.write(to: url)
    }

    private static func render(_ view: some View, scheme: ColorScheme, to url: URL) {
        let content = view
            .padding(Tokens.Metrics.shadowMargin)
            .background(Tokens.Palette.surfaceSolid)
            .environment(\.colorScheme, scheme)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        guard let image = renderer.cgImage else { return }
        let rep = NSBitmapImageRep(cgImage: image)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif
