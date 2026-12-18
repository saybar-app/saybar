<p align="center">
  <img src=".github/readme/header.png" alt="Saybar. Say it. It's sorted. Voice notes from your Mac's menu bar, sorted and linked on device." width="880">
</p>

<p align="center">
  <a href="https://github.com/saybar-app/saybar/releases/latest"><img src=".github/readme/download.png" alt="Download for Mac" height="52"></a>
  &nbsp;
  <a href="https://saybar.app"><img src=".github/readme/website.png" alt="saybar.app" height="52"></a>
</p>

<p align="center"><sub>Version 1.0 · Free and open source under the MIT License · macOS 26 or later · Apple Silicon</sub></p>

<br>

## Good thoughts turn up at bad moments

You have thousands of thoughts a day. The useful ones turn up halfway through an email, in the middle of a call, three tabs deep in something else. Keeping one means opening another app, finding the right note, typing it out and finding your place again. So you tell yourself you'll remember. You usually don't.

**Saybar keeps them for you.** Hold a key, say it in a breath, let go and carry on. It's saved, sorted into the right category and linked to what it relates to, all on your Mac, so later it's right where you'd look.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/readme/notes-dark.png">
    <img src=".github/readme/notes-light.png" alt="The Notes window: notes as cards grouped by day, each tagged with its category, beside a sidebar of categories" width="880">
  </picture>
</p>

## How it works

**1. Hold and speak.** Hold <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>Space</kbd> wherever you are. No app to open, no note to find. A small pill drops out of the menu bar and shows your words as they land, so you know it heard you.

**2. Let go. Carry on.** The note is saved the moment you let go. Nothing to name, file or confirm, and if anything after that goes wrong, your words are still there, waiting in Inbox.

**3. Find it where you'd look.** Apple Intelligence on your Mac files it in the right category, or starts a new one, and links it to the notes it relates to, with the reason why. Wrong place? Click the category on the toast and pick another; Saybar remembers next time.

## See how it connects

The graph shows each category as a glowing hub with its notes around it. Hover a note to read it, click one to see what it's linked to and why, or drag one onto another to link them yourself.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/readme/graph-dark.png">
    <img src=".github/readme/graph-light.png" alt="The graph: category hubs with their notes around them, and an open note listing two related notes with the reasons they're related" width="880">
  </picture>
</p>

## Private by design

- **Heard on device.** Apple's on-device speech recognition turns your voice into text as you speak. The words are kept; the sound isn't.
- **Thought about on device.** Apple Intelligence picks the category on your Mac. Without it, Saybar files a note next to the ones it's most like.
- **Kept on device.** One small database in your Library folder. Export every note as Markdown whenever you like, or erase the lot.

No account, no analytics, no crash reports. The only network request is the update check, and you can switch it off.

## Get started

<table>
<tr>
<td width="52%">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/readme/welcome-dark.png">
  <img src=".github/readme/welcome-light.png" alt="The welcome window: Say it. It's saved." width="100%">
</picture>
</td>
<td valign="middle">

1. Download Saybar from [saybar.app](https://saybar.app) or the [latest release](https://github.com/saybar-app/saybar/releases/latest).
2. Open the disk image and drag Saybar to Applications.
3. Open it. A short welcome asks for the microphone, says why, and has you make a first note.

It lives in the menu bar, stays out of the Dock and keeps itself up to date.

</td>
</tr>
</table>

## Shortcuts

| Shortcut | What it does |
| --- | --- |
| Hold <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>Space</kbd> | Record a voice note; let go to save |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>N</kbd> | Type a note |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>O</kbd> | Open the Notes window |

Every shortcut can be changed in Settings, along with the capture mode (hold, or tap and pause), the toast's position and timing, sounds, opening at login and the menu-bar icon.

## Requirements

- macOS 26 or later on Apple Silicon.
- A microphone for voice notes. Typed notes work without one.
- Apple Intelligence is optional: without it, notes are filed by similarity instead.

## Building from source

1. Open `Saybar.xcodeproj` in Xcode 26 or later.
2. To sign with your own Apple developer team, create `Support/Signing.local.xcconfig` containing `DEVELOPMENT_TEAM = YOURTEAMID`. Without it, Xcode signs the app to run on your Mac only.
3. Build and run the `Saybar` scheme. Run the tests with Product › Test.

Debug builds never check for updates; release builds use the feed set in `Support/Distribution.xcconfig`.

## Licence

MIT. See [LICENSE](LICENSE). 