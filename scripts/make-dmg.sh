#!/bin/bash
# Makes the release disk image: Saybar.app and a link to Applications in a designed Finder window,
# with the app icon as the volume icon. Then mounts the result afresh and checks the layout held.
#
#   scripts/make-dmg.sh <path to Saybar.app> <output .dmg> <work folder>
#
# The background comes from scripts/make-dmg-background.swift (Support/DiskImage/); Finder lays out
# the window through scripts/dmg-window.applescript, so the first run asks to let the terminal
# control Finder. A volume named Saybar must not be mounted while this runs.
set -euo pipefail

APP="${1:?usage: scripts/make-dmg.sh <app> <dmg> <work folder>}"
DMG="${2:?usage: scripts/make-dmg.sh <app> <dmg> <work folder>}"
WORK="${3:?usage: scripts/make-dmg.sh <app> <dmg> <work folder>}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NAME="Saybar"
VOLUME="/Volumes/$NAME"

# The window shows 660 by 420 points of picture; icon centres match the picture's drawing.
LEFT=200; TOP=120; WIDTH=660; HEIGHT=420
APP_X=170; APP_Y=150; APPLICATIONS_X=490; APPLICATIONS_Y=150

fail() { echo "make-dmg: $*" >&2; exit 1; }
[ ! -e "$VOLUME" ] || fail "eject the disk image mounted at $VOLUME first"
[ -f "$APP/Contents/Resources/AppIcon.icns" ] || fail "$APP has no AppIcon.icns"

# Finder's bounds include the title bar, so add its height to show the whole picture.
TITLE_BAR="$(swift -e 'import AppKit; let content = NSRect(x: 0, y: 0, width: 100, height: 100); print(Int(NSWindow.frameRect(forContentRect: content, styleMask: [.titled, .closable, .miniaturizable, .resizable]).height - 100))' 2>/dev/null)"
[ -n "$TITLE_BAR" ] || fail "couldn't measure the title bar"

STAGE="$WORK/dmg-stage"
RW="$WORK/dmg-rw.dmg"
rm -rf "$STAGE" "$RW" && mkdir -p "$STAGE/.background"
cp -R "$APP" "$STAGE/$NAME.app"
SetFile -a E "$STAGE/$NAME.app"   # show "Saybar", not "Saybar.app"
ln -s /Applications "$STAGE/Applications"
tiffutil -cathidpicheck "$ROOT/Support/DiskImage/background.png" "$ROOT/Support/DiskImage/background@2x.png" \
    -out "$STAGE/.background/background.tiff" >/dev/null 2>&1

SIZE_MB=$(( $(du -sm "$STAGE" | cut -f1) + 20 ))
hdiutil create -quiet -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format UDRW -size "${SIZE_MB}m" -ov "$RW"
hdiutil attach -quiet -readwrite -noverify -noautoopen "$RW"
trap 'hdiutil detach -quiet -force "$VOLUME" 2>/dev/null || true' EXIT

echo "Laying out the window in Finder…"
# Finder takes a moment to notice a newly attached volume.
for _ in $(seq 1 20); do
    [ "$(osascript -e "tell application \"Finder\" to exists disk \"$NAME\"")" = "true" ] && break
    sleep 0.5
done
osascript "$ROOT/scripts/dmg-window.applescript" "$NAME" "$NAME.app" \
    "$LEFT" "$TOP" "$((LEFT + WIDTH))" "$((TOP + HEIGHT + TITLE_BAR))" "$APP_X" "$APP_Y" "$APPLICATIONS_X" "$APPLICATIONS_Y" >/dev/null
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -f "$VOLUME/.DS_Store" ] && break; sleep 0.5; done
[ -f "$VOLUME/.DS_Store" ] || fail "Finder didn't save the window layout"
# The volume icon goes in after the layout: saving it, Finder deletes .VolumeIcon.icns and clears
# the volume's custom-icon flag.
cp "$APP/Contents/Resources/AppIcon.icns" "$VOLUME/.VolumeIcon.icns"
SetFile -a C "$VOLUME"
rm -rf "$VOLUME/.fseventsd"
sync
hdiutil detach -quiet "$VOLUME" || { sleep 2; hdiutil detach -quiet -force "$VOLUME"; }
hdiutil convert -quiet "$RW" -format UDZO -imagekey zlib-level=9 -ov -o "$DMG"
rm -rf "$STAGE" "$RW"

echo "Checking the window on a fresh mount…"
hdiutil attach -quiet -readonly -noverify -noautoopen "$DMG"
for _ in $(seq 1 20); do
    [ "$(osascript -e "tell application \"Finder\" to exists disk \"$NAME\"")" = "true" ] && break
    sleep 0.5
done
GetFileInfo -a "$VOLUME" | grep -q C && cmp -s "$VOLUME/.VolumeIcon.icns" "$APP/Contents/Resources/AppIcon.icns" \
    || fail "the volume icon didn't stick"
python3 - "$VOLUME/.DS_Store" "$NAME" <<'EOF' || fail "the window's background picture didn't stick"
import plistlib, struct, sys
data = open(sys.argv[1], "rb").read()
start = data.find(b"icvpblob")
length = struct.unpack(">I", data[start + 8:start + 12])[0]
options = plistlib.loads(data[start + 12:start + 12 + length])
alias = options.get("backgroundImageAlias", b"")
assert options.get("backgroundType") == 2 and options.get("iconSize") == 128.0
assert b"background.tiff" in alias and b".background" in alias and sys.argv[2].encode() in alias
EOF
LAYOUT="$(osascript <<EOF
tell application "Finder"
	open disk "$NAME"
	delay 1
	set theWindow to container window of disk "$NAME"
	set theOptions to icon view options of theWindow
	set found to {bounds of theWindow, toolbar visible of theWindow, statusbar visible of theWindow, pathbar visible of theWindow, icon size of theOptions, position of item "$NAME.app" of theWindow, position of item "Applications" of theWindow}
	close theWindow
	return found
end tell
EOF
)"
EXPECTED="$LEFT, $TOP, $((LEFT + WIDTH)), $((TOP + HEIGHT + TITLE_BAR)), false, false, false, 128, $APP_X, $APP_Y, $APPLICATIONS_X, $APPLICATIONS_Y"
[ "$LAYOUT" = "$EXPECTED" ] || fail "the window layout didn't stick: got $LAYOUT, expected $EXPECTED"
hdiutil detach -quiet "$VOLUME"
trap - EXIT
echo "Disk image laid out and checked: $DMG"
