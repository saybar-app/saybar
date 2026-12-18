-- Lays out the release disk image's window in Finder, which records it in the image's .DS_Store.
-- Used by scripts/release.sh on the image while it is mounted read-write:
--   osascript scripts/dmg-window.applescript <volume> <app> <left> <top> <right> <bottom> <appX> <appY> <applicationsX> <applicationsY>
-- Bounds are the window's frame on screen; positions are icon centres inside the window.
on run arguments
	set {volumeName, appName} to {item 1 of arguments, item 2 of arguments}
	set windowBounds to {(item 3 of arguments) as integer, (item 4 of arguments) as integer, (item 5 of arguments) as integer, (item 6 of arguments) as integer}
	set appPosition to {(item 7 of arguments) as integer, (item 8 of arguments) as integer}
	set applicationsPosition to {(item 9 of arguments) as integer, (item 10 of arguments) as integer}
	tell application "Finder"
		tell disk volumeName
			open
			set theWindow to container window
			set current view of theWindow to icon view
			set toolbar visible of theWindow to false
			set statusbar visible of theWindow to false
			set pathbar visible of theWindow to false
			set bounds of theWindow to windowBounds
			set theOptions to icon view options of theWindow
			set arrangement of theOptions to not arranged
			set icon size of theOptions to 128
			set text size of theOptions to 13
			set label position of theOptions to bottom
			set shows item info of theOptions to false
			set shows icon preview of theOptions to true
			set background picture of theOptions to file ".background:background.tiff"
			set position of item appName of theWindow to appPosition
			set position of item "Applications" of theWindow to applicationsPosition
			update without registering applications
			delay 1
			close
			-- Opening and closing once more makes Finder write the final state to .DS_Store.
			open
			delay 1
			close
		end tell
	end tell
end run
