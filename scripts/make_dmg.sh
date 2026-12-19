#!/bin/bash
# Builds build/TopNotch-<version>.dmg: the app next to an Applications shortcut on a
# background that says "drag the app into Applications".
#   scripts/make_dmg.sh             -> builds the app first, then the disk image
#   SKIP_BUILD=1 scripts/make_dmg.sh -> packs the existing build/TopNotch.app
set -euo pipefail
cd "$(dirname "$0")/.."

[ "${SKIP_BUILD:-}" = "1" ] || scripts/build_app.sh
APP="build/TopNotch.app"
[ -d "$APP" ] || { echo "Missing $APP"; exit 1; }

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
VOLNAME="Top Notch"
DMG="build/TopNotch-$VERSION.dmg"
STAGE="$(mktemp -d)"
RW="$(mktemp -u).dmg"
trap 'rm -rf "$STAGE" "$RW"' EXIT

# 1. Stage the contents.
cp -R "$APP" "$STAGE/Top Notch.app"
ln -s /Applications "$STAGE/Applications"
mkdir "$STAGE/.background"
cp scripts/assets/dmg-background.tiff "$STAGE/.background/background.tiff"

# 2. Writable image, so Finder can store the window layout in it.
hdiutil create -quiet -srcfolder "$STAGE" -volname "$VOLNAME" -fs HFS+ -format UDRW -ov "$RW"
# Detach any stale mount with the same name first.
[ -d "/Volumes/$VOLNAME" ] && hdiutil detach -quiet "/Volumes/$VOLNAME" -force || true
DEVICE="$(hdiutil attach -readwrite -noverify -noautoopen "$RW" | awk '/Apple_HFS/ {print $1}')"
MOUNT="/Volumes/$VOLNAME"

# 3. Window layout (needs Finder automation; the image still works without it).
if ! osascript >/dev/null <<APPLESCRIPT
tell application "Finder"
    tell disk "$VOLNAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 120, 840, 548}
        set opts to the icon view options of container window
        set arrangement of opts to not arranged
        set icon size of opts to 112
        set text size of opts to 13
        set background picture of opts to file ".background:background.tiff"
        set position of item "Top Notch.app" of container window to {160, 205}
        set position of item "Applications" of container window to {480, 205}
        update without registering applications
        delay 1
        close
    end tell
end tell
APPLESCRIPT
then
    echo "warning: could not set the Finder window layout (allow Terminal to control Finder); the DMG still works."
fi
SetFile -a C "$MOUNT" 2>/dev/null || true   # use the volume icon if one is added later
sync
hdiutil detach -quiet "$DEVICE"

# 4. Compressed, read-only final image.
rm -f "$DMG"
hdiutil convert -quiet "$RW" -format UDZO -imagekey zlib-level=9 -o "$DMG"
echo "Built $DMG ($(du -h "$DMG" | cut -f1))"
