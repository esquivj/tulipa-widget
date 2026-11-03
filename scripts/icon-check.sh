#!/bin/bash
# Renders the app icon the way iOS draws it, with Icon Composer's own renderer: every appearance at 1024, and the Home
# Screen, Spotlight and Settings sizes as an iPhone draws them (3x), plain and tinted. Look at them against the icon
# rules before shipping a change to the icon.
# Usage: scripts/icon-check.sh [ICON_FILE] [OUT_DIR]
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
ICON="${1:-$REPO/Apps/iOS/AppIcon.icon}"
OUT="${2:-$REPO/shots}"
ICTOOL="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
[ -x "$ICTOOL" ] || { echo "no Icon Composer renderer at $ICTOOL (it comes with Xcode 26 and later)" >&2; exit 1; }
mkdir -p "$OUT"

render() { # NAME RENDITION POINTS SCALE
  rm -f "$OUT/icon-$1.png"
  "$ICTOOL" "$ICON" --export-image --output-file "$OUT/icon-$1.png" --platform iOS --rendition "$2" \
    --width "$3" --height "$3" --scale "$4" >/dev/null
  [ -s "$OUT/icon-$1.png" ] || { echo "the renderer wrote nothing for $1" >&2; exit 1; }
}

for rendition in Default Dark ClearLight ClearDark TintedLight TintedDark; do render "$rendition" "$rendition" 1024 1; done
for points in 60 40 29; do render "Default-$points" Default "$points" 3; render "TintedDark-$points" TintedDark "$points" 3; done
echo "wrote 12 renders of $(basename "$ICON") to $OUT/icon-*.png"
