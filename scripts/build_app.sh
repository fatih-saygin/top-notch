#!/bin/bash
# Builds TopNotch.app with SwiftPM (no Xcode needed).
#   scripts/build_app.sh            -> build/TopNotch.app
#   scripts/build_app.sh --install  -> also copies it to /Applications
# Set SIGN_IDENTITY to a code-signing identity (e.g. a self-signed "TopNotch Dev" certificate)
# so that macOS keeps granted permissions between rebuilds. Without it the app is ad-hoc signed.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${CONFIG:-release}"
swift build -c "$CONFIG" --product TopNotch 2>&1 | grep -v "ld: warning: search path" || true
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
[ -x "$BIN_DIR/TopNotch" ] || { echo "Build failed"; exit 1; }

APP="build/TopNotch.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/TopNotch" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp -R Resources/en.lproj Resources/tr.lproj "$APP/Contents/Resources/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

IDENTITY="${SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ] && security find-identity -v -p codesigning 2>/dev/null | grep -q "TopNotch Dev"; then
    IDENTITY="TopNotch Dev"
fi
codesign --force --sign "${IDENTITY:--}" --identifier io.github.fatih-saygin.topnotch "$APP"
echo "Built $APP (signed: ${IDENTITY:-ad-hoc})"

if [ "${1:-}" = "--install" ]; then
    pkill -x TopNotch 2>/dev/null || true
    rm -rf "/Applications/Top Notch.app"
    cp -R "$APP" "/Applications/Top Notch.app"
    echo "Installed to /Applications/Top Notch.app"
fi
