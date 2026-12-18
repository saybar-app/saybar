import Foundation

/// Every string the interface shows. Views read from here; nothing user-facing is written inline.
enum Strings {
    static let appName = String(localized: "Saybar")

    enum Menu {
        static let newVoiceNote = String(localized: "New Voice Note")
        static let newTypedNote = String(localized: "New Typed Note")
        static let openNotes = String(localized: "Open Notes")
        static let settings = String(localized: "Settings…")
        static let checkForUpdates = String(localized: "Check for Updates…")
        static let quit = String(localized: "Quit")
        static let statusItem = String(localized: "Saybar")
        static let recording = String(localized: "Saybar, recording")
    }

    enum Voice {
        static let listening = String(localized: "Listening…")
        static let releaseToSave = String(localized: "Release to save")
        static let pauseToSave = String(localized: "Pause to save")
        static let gettingReady = String(localized: "Getting voice ready…")
        static let readyLater = String(localized: "Voice notes will work once the download finishes. Typing works now.")
        static let ready = String(localized: "Voice notes are ready.")
        static let downloadFailed = String(localized: "Voice couldn't be set up. Check your internet connection and try again.")
        static let unsupported = String(localized: "Voice notes aren't available on this Mac.")
        static let microphoneOff = String(localized: "Microphone access is off. Turn it on in System Settings.")
        static let couldNotStart = String(localized: "Couldn't start the microphone. Check that one is connected and try again.")
        static let openSettings = String(localized: "Open Settings")

        /// "0:42"
        static func elapsed(_ seconds: Int) -> String {
            Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
        }

        static func gettingReadyProgress(_ percent: Int) -> String {
            String(localized: "Getting voice ready… \(percent)%")
        }
    }

    enum MainMenu {
        static let edit = String(localized: "Edit")
        static let undo = String(localized: "Undo")
        static let redo = String(localized: "Redo")
        static let cut = String(localized: "Cut")
        static let copy = String(localized: "Copy")
        static let paste = String(localized: "Paste")
        static let selectAll = String(localized: "Select All")
        static let window = String(localized: "Window")
        static let close = String(localized: "Close")
        static let quit = String(localized: "Quit Saybar")
    }

    enum Capture {
        static let placeholder = String(localized: "What's on your mind?")
        static let returnHint = String(localized: "Return to save")
        static let fieldLabel = String(localized: "New note")
        static let saveFailed = String(localized: "Couldn't save the note. The text is on your clipboard.")
    }

    enum Toast {
        static let inbox = String(localized: "Inbox")
        static let undo = String(localized: "Undo")
        static let dismiss = String(localized: "Dismiss")
        static let sorting = String(localized: "Sorting")
        static let newCategory = String(localized: "New Category")
        static let categoryNamePlaceholder = String(localized: "Category name")
        static let changeCategory = String(localized: "Change category")
        static let removed = String(localized: "Note removed")

        static func savedTo(_ category: String) -> String {
            String(localized: "Saved to \(category)")
        }

        static func filedUnder(_ category: String) -> String {
            String(localized: "Filed under \(category)")
        }

        static func announcement(_ category: String, _ text: String) -> String {
            String(localized: "Saved to \(category). \(text)")
        }

        static func announcementSaved(_ text: String) -> String {
            String(localized: "Saved. \(text)")
        }

        static func relatedTo(_ note: String, _ category: String) -> AttributedString {
            var noteText = AttributedString(note)
            noteText.inlinePresentationIntent = .emphasized
            var categoryText = AttributedString(category)
            categoryText.inlinePresentationIntent = .emphasized
            return AttributedString(localized: "Related to \(noteText) in \(categoryText)")
        }
    }

    enum Notes {
        static let windowTitle = String(localized: "Notes")
        static let allNotes = String(localized: "All Notes")
        static let categories = String(localized: "Categories")
        static let spaceKey = String(localized: "Space")
        static let showAllSuggestions = String(localized: "Show All Suggestions")
        static let closeNote = String(localized: "Close")

        /// VoiceOver label for a key-cap row: "Control Option Space".
        static func shortcutLabel(_ keys: [String]) -> String {
            keys.joined(separator: " ")
        }

        /// VoiceOver label for a related note: "Book the flights, in Trip. Both mention flights".
        static func relatedLabel(_ text: String, category: String?, reason: String) -> String {
            [text, category, reason].compactMap { $0 }.joined(separator: ". ")
        }

        /// VoiceOver label for a note card: "Voice note. Book the flights. 3:58 PM. Trip".
        static func cardLabel(_ text: String, time: Date, categories: [String], isVoice: Bool) -> String {
            let parts = [isVoice ? String(localized: "Voice note") : nil, text, time.formatted(date: .omitted, time: .shortened)]
                + categories.map(Optional.some)
            return parts.compactMap { $0 }.joined(separator: ". ")
        }

        /// VoiceOver label for a note in the graph: "Book the train tickets, in Trip".
        static func graphNoteLabel(_ title: String, category: String) -> String {
            String(localized: "\(title), in \(category)")
        }

        /// VoiceOver label for a sidebar page: "Trip, 5 notes".
        static func pageLabel(_ title: String, count: Int) -> String {
            String(localized: "\(title), \(count) notes")
        }
        static let recentlyDeleted = String(localized: "Recently Deleted")
        static let newCategory = String(localized: "New Category…")
        static let searchPrompt = String(localized: "Search")
        static let results = String(localized: "Results")
        static let list = String(localized: "List")
        static let graph = String(localized: "Graph")
        static let today = String(localized: "Today")
        static let yesterday = String(localized: "Yesterday")
        static let related = String(localized: "Related")
        static let noRelated = String(localized: "No related notes yet.")
        static let linkedByYou = String(localized: "Linked by you")
        static let similarWording = String(localized: "Similar wording")
        static let rename = String(localized: "Rename…")
        static let renameTitle = String(localized: "Rename Category")
        static let renameAction = String(localized: "Rename")
        static let colour = String(localized: "Colour")
        static let mergeInto = String(localized: "Merge Into")
        static let delete = String(localized: "Delete…")
        static let deleteAction = String(localized: "Delete")
        static let deleteCategoryMessage = String(localized: "Its notes move to Inbox.")
        static let cancel = String(localized: "Cancel")
        static let create = String(localized: "Create")
        static let mergeAction = String(localized: "Merge")
        static let addCategory = String(localized: "Add Category")
        static let deleteNote = String(localized: "Delete Note")
        static let restore = String(localized: "Restore")
        static let deleteNow = String(localized: "Delete Now")
        static let deleteNowTitle = String(localized: "Delete this note now?")
        static let emptyRecentlyDeletedAction = String(localized: "Empty")
        static let emptyRecentlyDeletedTitle = String(localized: "Delete every note in Recently Deleted?")
        static let cannotBeUndone = String(localized: "This can't be undone.")
        static let recentlyDeletedFooter = String(localized: "Notes here are removed after 30 days.")
        static let confirm = String(localized: "Confirm")
        static let remove = String(localized: "Remove")
        static let emptyAllNotes = String(localized: "Hold these keys and say something.")
        static let emptyInbox = String(localized: "Nothing waiting to be sorted.")
        static let emptyCategory = String(localized: "No notes here yet.")
        static let emptyRecentlyDeleted = String(localized: "Nothing deleted in the last 30 days.")
        static let colourNames = [
            String(localized: "Sky"), String(localized: "Sage"), String(localized: "Lavender"), String(localized: "Rose"),
            String(localized: "Teal"), String(localized: "Slate"), String(localized: "Plum"), String(localized: "Moss"),
        ]

        static func bothMention(_ words: String) -> String {
            String(localized: "Both mention \(words)")
        }

        static func created(_ date: Date) -> String {
            String(localized: "Created \(date.formatted(date: .long, time: .shortened))")
        }

        static func removesIn(_ days: Int) -> String {
            days <= 1 ? String(localized: "Removes tomorrow") : String(localized: "Removes in \(days) days")
        }

        static func deleteCategoryTitle(_ name: String) -> String {
            String(localized: "Delete \(name)?")
        }

        static func nameTakenTitle(_ name: String) -> String {
            String(localized: "A category called \(name) already exists")
        }

        static func mergeMessage(_ source: String, _ target: String) -> String {
            String(localized: "Merge \(source) into \(target)? Its notes move there.")
        }

        static func removeCategory(_ name: String) -> String {
            String(localized: "Remove \(name)")
        }

        static func noMatches(_ query: String) -> String {
            String(localized: "No notes match “\(query)”.")
        }
    }

    enum Sorting {
        static let appleIntelligence = String(localized: "Notes are sorted on this Mac with Apple Intelligence.")
        static let appleIntelligenceOff = String(localized: "Apple Intelligence is off, so notes are filed next to the notes they're most like. New categories come from you.")
        static let modelNotReady = String(localized: "Apple Intelligence is getting ready. Until then, notes are filed next to the notes they're most like.")
        static let deviceNotEligible = String(localized: "This Mac can't run Apple Intelligence, so notes are filed next to the notes they're most like. New categories come from you.")
        static let similarity = String(localized: "Notes are filed next to the notes they're most like. New categories come from you.")
    }

    enum Welcome {
        static let windowTitle = String(localized: "Welcome")
        static let introTitle = String(localized: "Say it. It's saved.")
        static let introBody = String(localized: "Hold a shortcut, speak, and your note is saved, sorted and linked, all on this Mac.")
        static let micTitle = String(localized: "Your voice stays here")
        static let micBody = String(localized: "The app listens only while you hold the shortcut, and turns speech into text on this Mac. Nothing is sent anywhere.")
        static let allowMicrophone = String(localized: "Allow Microphone")
        static let micGranted = String(localized: "The microphone is on.")
        static let micDenied = String(localized: "Microphone access is off. Turn it on in System Settings, then come back. Typing works either way.")
        static let openSystemSettings = String(localized: "Open System Settings")
        static let tryTitle = String(localized: "Try it")
        static let tryHold = String(localized: "Hold these keys, say something, then let go.")
        static let tryTap = String(localized: "Press these keys, say something, then pause.")
        static let tryPreparing = String(localized: "Getting voice ready…")
        static let trySaved = String(localized: "Saved. That's all there is to it.")
        static let tryTyping = String(localized: "Prefer typing? Press these keys instead.")
        static let next = String(localized: "Continue")
        static let back = String(localized: "Back")
        static let done = String(localized: "Done")
        static let demoWords = String(localized: "Book the train tickets for Friday")
        static let demoCategory = String(localized: "Trip")

        static func preparingProgress(_ percent: Int) -> String {
            String(localized: "Getting voice ready… \(percent)%")
        }

        static func step(_ index: Int, of count: Int) -> String {
            String(localized: "Step \(index) of \(count)")
        }
    }

    enum Settings {
        static let title = String(localized: "Settings")
        static let generalTab = String(localized: "General")
        static let shortcutsTab = String(localized: "Shortcuts")
        static let aiTab = String(localized: "AI")
        static let dataTab = String(localized: "Data")
        static let aboutTab = String(localized: "About")

        static let openAtLogin = String(localized: "Open at login")
        static let loginNeedsApproval = String(localized: "Allow it in System Settings › General › Login Items.")
        static let openLoginItems = String(localized: "Open Login Items")
        static let loginFailed = String(localized: "Couldn't change this. Try again from System Settings › General › Login Items.")
        static let showInMenuBar = String(localized: "Show in menu bar")
        static let hiddenIconHint = String(localized: "With the icon hidden, open the app again from Finder or Spotlight to get back here. The shortcuts keep working.")

        static let voiceNoteShortcut = String(localized: "Voice note")
        static let typedNoteShortcut = String(localized: "Typed note")
        static let openNotesShortcut = String(localized: "Open Notes")
        static let recordShortcut = String(localized: "Type a shortcut")
        static let resetShortcut = String(localized: "Reset")
        static let shortcutsHint = String(localized: "Click a shortcut, then press the keys you want. Escape cancels.")
        static let needsModifier = String(localized: "Use Control, Option or Command with it.")
        static let reservedShortcut = String(localized: "That one belongs to the system. Try another.")
        static let shortcutUnavailable = String(localized: "The system wouldn't take this shortcut. Try another.")

        static func sameShortcut(_ other: String) -> String {
            String(localized: "\(other) already uses it.")
        }

        static let voiceSection = String(localized: "Voice")
        static let speechReady = String(localized: "Ready. Speech is turned into text on this Mac.")
        static let speechNeedsDownload = String(localized: "The voice model downloads once from Apple, then everything stays on this Mac.")
        static let speechFailed = String(localized: "The voice model couldn't download. Check your connection and try again.")
        static let speechUnsupported = String(localized: "Voice notes aren't available for your language on this Mac. Typing still works.")
        static let speechChecking = String(localized: "Checking…")
        static let downloadVoice = String(localized: "Download")
        static let tryAgain = String(localized: "Try Again")

        static func speechDownloading(_ percent: Int) -> String {
            String(localized: "Downloading… \(percent)%")
        }

        static let notesSection = String(localized: "Your notes")
        static let notesStoredHint = String(localized: "Notes are stored only on this Mac.")
        static let showInFinder = String(localized: "Show in Finder")
        static let exportAll = String(localized: "Export All Notes…")
        static let exportPrompt = String(localized: "Export")
        static let exportFailed = String(localized: "Couldn't export. Check the folder can be written to and try again.")
        static let eraseSection = String(localized: "Erase")
        static let eraseHint = String(localized: "Delete every note, category and link on this Mac, including Recently Deleted.")
        static let eraseEverything = String(localized: "Erase Everything…")
        static let eraseTitle = String(localized: "Erase all notes?")
        static let eraseAction = String(localized: "Erase Everything")
        static let eraseFailed = String(localized: "Couldn't erase. Quit the app, open it again and try once more.")

        static func exported(_ count: Int) -> String {
            String(localized: "Exported \(count) notes.")
        }

        static func exportFolderName(_ date: String) -> String {
            String(localized: "\(Strings.appName) Export \(date)")
        }

        static let openSource = String(localized: "Free and open source under the MIT License.")
        static let sourceCode = String(localized: "Source Code")
        static let showWelcome = String(localized: "Show Welcome Again")
        static let checkForUpdates = String(localized: "Check for Updates")
        static let checkAutomatically = String(localized: "Check for updates automatically")
        static let updatesHint = String(localized: "The update check is the only time the app goes online. It sends the app's version and nothing else of yours.")

        static func version(_ version: String, _ build: String) -> String {
            String(localized: "Version \(version) (\(build))")
        }
        static let toastSection = String(localized: "Toast")
        static let position = String(localized: "Position")
        static let duration = String(localized: "Duration")
        static let bottomRight = String(localized: "Bottom Right")
        static let bottomLeft = String(localized: "Bottom Left")
        static let topRight = String(localized: "Top Right")
        static let captureSection = String(localized: "Capture")
        static let voiceShortcut = String(localized: "Voice shortcut")
        static let holdToTalk = String(localized: "Hold to talk")
        static let tapToToggle = String(localized: "Tap to start and stop")
        static let sortingSection = String(localized: "Sorting")
        static let soundSection = String(localized: "Sound")
        static let playSounds = String(localized: "Play sounds")

        static func seconds(_ value: Int) -> String {
            String(localized: "\(value) seconds")
        }
    }

    enum Errors {
        static let storeOpenFailedTitle = String(localized: "Your notes couldn't be opened")
        static let storeOpenFailedBody = String(localized: "Restart your Mac and open the app again. If it keeps happening, check that your disk has free space.")
        static let ok = String(localized: "OK")
    }

    #if DEBUG
    /// Sample words for debug screenshots only.
    enum Debug {
        static let sampleToast = "Book the domestic flights before the Lisbon trip on Friday"
        static let samplePill = "Book the domestic flights before Friday"
    }
    #endif
}
