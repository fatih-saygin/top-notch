#!/bin/bash
# Regenerates Resources/AppIcon.icns and scripts/assets/dmg-background.tiff from scripts/assets/draw.swift.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
DRAW="scripts/assets/draw.swift"
swiftc -O "$DRAW" -o "$TMP/draw" 2>&1 | grep -v "search path" || true

ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    "$TMP/draw" icon "$size" "$ICONSET/icon_${size}x${size}.png"
    "$TMP/draw" icon "$((size * 2))" "$ICONSET/icon_${size}x${size}@2x.png"
done
iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns

"$TMP/draw" dmg 640 400 1 "$TMP/bg.png"
"$TMP/draw" dmg 640 400 2 "$TMP/bg@2x.png"
tiffutil -cathidpicheck "$TMP/bg.png" "$TMP/bg@2x.png" -out scripts/assets/dmg-background.tiff 2>/dev/null
echo "Assets written: Resources/AppIcon.icns, scripts/assets/dmg-background.tiff"
