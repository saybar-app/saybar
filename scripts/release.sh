#!/bin/bash
# Builds a release of Saybar: archive, Developer ID signing, notarisation, stapling, a disk image, and the
# Sparkle update feed. Run it on the Mac that holds the signing certificate and keys.
#
#   scripts/release.sh <version> <build>            e.g. scripts/release.sh 1.0 1
#   scripts/release.sh <version> <build> --dry-run  builds and packages without signing or notarising
#
# Needs, once per Mac (see Support/Distribution.xcconfig):
#   - Support/Signing.local.xcconfig with DEVELOPMENT_TEAM
#   - a "Developer ID Application" certificate in the keychain
#   - notarisation credentials stored with:
#       xcrun notarytool store-credentials "$NOTARY_PROFILE" --apple-id <id> --team-id <team>
#   - Sparkle's update-signing key in the keychain (generate_keys), with its public half in
#     SAYBAR_UPDATE_PUBLIC_KEY, and SAYBAR_UPDATE_FEED_URL set
#   - SAYBAR_SOURCE_URL set to the public GitHub repository, whose releases hold the disk images
# Output goes to build/release/<version>/: the .dmg to upload and appcast.xml to publish.
#
# Run it in the foreground, in Terminal: the first time, macOS asks whether generate_appcast may use
# the update-signing key in the keychain (choose Always Allow), and a background job can't show that.
set -euo pipefail

VERSION="${1:?usage: scripts/release.sh <version> <build> [--dry-run]}"
BUILD="${2:?usage: scripts/release.sh <version> <build> [--dry-run]}"
DRY_RUN="${3:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-Saybar-notary}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build/release/$VERSION"
WORK="$ROOT/build/release-work/$VERSION"
ARCHIVE="$WORK/Saybar.xcarchive"
APP_NAME="Saybar"

fail() { echo "release: $*" >&2; exit 1; }
setting() { xcodebuild -project "$ROOT/Saybar.xcodeproj" -scheme Saybar -configuration Release -showBuildSettings 2>/dev/null | awk -F' = ' -v key="$1" '$1 ~ "^ *"key"$" { print $2; exit }'; }

cd "$ROOT"
[ -z "$(git status --porcelain)" ] || [ "$DRY_RUN" = "--dry-run" ] || fail "commit or stash your changes first"
BUNDLE_ID="$(setting PRODUCT_BUNDLE_IDENTIFIER)"
[[ "$BUNDLE_ID" != com.example.* ]] || [ "$DRY_RUN" = "--dry-run" ] || fail "choose the real bundle identifier first (it's still $BUNDLE_ID)"

if [ "$DRY_RUN" != "--dry-run" ]; then
    TEAM="$(setting DEVELOPMENT_TEAM)"
    [ -n "$TEAM" ] || fail "set DEVELOPMENT_TEAM in Support/Signing.local.xcconfig"
    security find-identity -v -p codesigning | grep -q "Developer ID Application:.*($TEAM)" \
        || fail "no Developer ID Application certificate for team $TEAM in the keychain"
    xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 \
        || fail "store notarisation credentials first: xcrun notarytool store-credentials \"$NOTARY_PROFILE\""
    FEED_URL="$(setting SAYBAR_UPDATE_FEED_URL)"
    SOURCE_URL="$(setting SAYBAR_SOURCE_URL)"
    [ -n "$FEED_URL" ] && [ -n "$(setting SAYBAR_UPDATE_PUBLIC_KEY)" ] && [ -n "$SOURCE_URL" ] \
        || fail "set SAYBAR_UPDATE_FEED_URL, SAYBAR_UPDATE_PUBLIC_KEY and SAYBAR_SOURCE_URL in Support/Distribution.xcconfig"
fi

rm -rf "$OUT" "$WORK" && mkdir -p "$OUT" "$WORK"
echo "Archiving $VERSION ($BUILD)…"
SIGNING=(CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=Developer ID Application" OTHER_CODE_SIGN_FLAGS=--timestamp)
[ "$DRY_RUN" = "--dry-run" ] && SIGNING=(CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=)
xcodebuild archive -project Saybar.xcodeproj -scheme Saybar -configuration Release \
    -destination 'generic/platform=macOS' -archivePath "$ARCHIVE" -derivedDataPath "$ROOT/build/release-derived" \
    MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" "${SIGNING[@]}" -quiet
APP="$ARCHIVE/Products/Applications/Saybar.app"
[ -d "$APP" ] || fail "the archive has no app"

if [ "$DRY_RUN" != "--dry-run" ]; then
    # Exporting for Developer ID re-signs everything inside the app, Sparkle's helpers included.
    # The archive alone leaves them with Sparkle's own signature, which notarisation rejects.
    echo "Exporting for Developer ID…"
    /usr/libexec/PlistBuddy -c "Add :method string developer-id" -c "Add :signingStyle string manual" \
        -c "Add :signingCertificate string Developer ID Application" -c "Add :teamID string $TEAM" \
        "$WORK/ExportOptions.plist" >/dev/null
    xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$WORK/export" \
        -exportOptionsPlist "$WORK/ExportOptions.plist" -quiet
    APP="$WORK/export/Saybar.app"
    [ -d "$APP" ] || fail "the export has no app"
fi

echo "Checking entitlements…"
ENTITLEMENTS="$(codesign -d --entitlements - --xml "$APP" 2>/dev/null || true)"
if echo "$ENTITLEMENTS" | grep -q "com.apple.security.network"; then fail "the app must not have a network entitlement"; fi

if [ "$DRY_RUN" != "--dry-run" ]; then
    codesign --verify --deep --strict "$APP" || fail "the app's signature doesn't verify"
    SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
    for code in "$APP" "$SPARKLE" "$SPARKLE/Versions/Current/Autoupdate" "$SPARKLE/Versions/Current/Updater.app" \
                "$SPARKLE"/Versions/Current/XPCServices/*.xpc; do
        DETAILS="$(codesign -dv --verbose=2 "$code" 2>&1)"
        echo "$DETAILS" | grep -q "^Authority=Developer ID Application:.*($TEAM)" && echo "$DETAILS" | grep -q "^Timestamp=" \
            || fail "$(basename "$code") isn't signed with the Developer ID and a secure timestamp"
    done
fi

echo "Making the disk image…"
STAGE="$OUT/dmg"
mkdir -p "$STAGE" && cp -R "$APP" "$STAGE/$APP_NAME.app" && ln -s /Applications "$STAGE/Applications"
DMG="$OUT/$APP_NAME-$VERSION.dmg"
hdiutil create -quiet -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
rm -rf "$STAGE"

if [ "$DRY_RUN" = "--dry-run" ]; then
    echo "Dry run done: $DMG (not signed for distribution, not notarised, no update feed)."
    exit 0
fi

codesign --sign "Developer ID Application" --timestamp "$DMG"
echo "Notarising (this takes a few minutes)…"
SUBMISSION="$(xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json)"
field() { printf '%s' "$SUBMISSION" | python3 -c 'import json, sys; t = sys.stdin.read(); print(json.loads(t[t.index("{"):])[sys.argv[1]])' "$1"; }
# notarytool exits 0 even when Apple rejects the upload, so check the verdict itself.
if [ "$(field status)" != "Accepted" ]; then
    xcrun notarytool log "$(field id)" --keychain-profile "$NOTARY_PROFILE" || true
    fail "notarisation came back $(field status); Apple's log is above"
fi
xcrun stapler staple "$DMG"
spctl --assess --type open --context context:primary-signature -v "$DMG"
spctl --assess --type execute -vv "$APP" 2>&1 | tee /dev/stderr | grep -q "source=Notarized Developer ID" \
    || fail "Gatekeeper doesn't accept the app as notarised"

echo "Writing the update feed…"
GENERATE_APPCAST="$(find "$ROOT/build" -path '*sparkle*' -name generate_appcast -type f -perm -u+x 2>/dev/null | head -1)"
[ -n "$GENERATE_APPCAST" ] || fail "Sparkle's generate_appcast wasn't found; build the app once in Xcode first"
# The disk image is downloaded from the GitHub release; the feed itself lives on the website.
"$GENERATE_APPCAST" "$OUT" --download-url-prefix "$SOURCE_URL/releases/download/v$VERSION/" --link "${FEED_URL%/*}"

echo
echo "Done. Upload $DMG to a release tagged v$VERSION at $SOURCE_URL,"
echo "then publish $OUT/appcast.xml at $FEED_URL."
