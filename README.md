# Saybar

Hold a shortcut, speak, and your note is saved, sorted and linked, all on your Mac.

Saybar lives in the menu bar. Hold the voice shortcut, say what's on your mind and let go: the
words become a note, a small toast shows where it was filed, and related notes are linked. Open
the Notes window to search, edit and re-file notes, or see them as a graph of categories and links.

Version 1.0. Free and open source under the MIT License.

## Download

Get the signed, notarised app from [saybar.app](https://saybar.app) or this repository's
Releases page, open the disk image and drag Saybar to Applications. It keeps itself up to date.

## Private by design

- Speech is turned into text on your Mac with Apple's on-device speech recognition.
- Notes are sorted into categories by Apple's on-device language model, where Apple
  Intelligence is available, and otherwise by comparing them with your other notes.
- Notes are stored only in a local database in your Library folder.
- No accounts, analytics or crash reporting. The only network request is the update check,
  which you can switch off.

## Requirements

- macOS 26 or later on Apple Silicon.
- A microphone for voice notes. Typed notes work without one.
- Apple Intelligence is optional: without it, notes are filed by similarity instead.

## Using it

| Shortcut | What it does |
| --- | --- |
| Hold Control + Option + Space | Record a voice note; let go to save |
| Control + Option + N | Type a note |
| Control + Option + O | Open the Notes window |

Shortcuts, capture mode, toast position and duration, sounds, open at login and the menu-bar
icon can all be changed in Settings. Settings › Data exports every note as Markdown.

## Building

1. Open `Saybar.xcodeproj` in Xcode 26 or later.
2. To sign with your own Apple developer team, create `Support/Signing.local.xcconfig`
   containing `DEVELOPMENT_TEAM = YOURTEAMID`. Without it, Xcode signs the app to run on your
   Mac only.
3. Build and run the `Saybar` scheme. Run the tests with Product › Test.

## Licence

MIT. See [LICENSE](LICENSE).
