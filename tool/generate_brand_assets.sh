#!/usr/bin/env bash
# Regenerates every committed product-logo artifact from the single source of
# truth, assets/branding/app_icon.svg:
#   - assets/branding/app_icon.png (1024 px master)
#   - android/app/src/main/res/mipmap-*/ic_launcher.png (legacy launcher icons)
#   - android/app/src/main/res/drawable/ic_launcher_foreground.png (adaptive-icon
#     foreground: background plate removed, artwork fitted to the 66 dp safe zone)
#   - ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png (alpha stripped, App
#     Store rejects transparency)
#
# Requires: rsvg-convert (librsvg), ImageMagick (`magick` or `convert`), python3.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/assets/branding/app_icon.svg"
MASTER="$ROOT/assets/branding/app_icon.png"
ANDROID_RES="$ROOT/android/app/src/main/res"
IOS_ICONS="$ROOT/ios/Runner/Assets.xcassets/AppIcon.appiconset"

for dep in rsvg-convert python3; do
  if ! command -v "$dep" >/dev/null 2>&1; then
    echo "missing dependency: $dep" >&2
    exit 1
  fi
done
MAGICK="$(command -v magick || command -v convert || true)"
if [ -z "$MAGICK" ]; then
  echo "missing dependency: ImageMagick (magick or convert)" >&2
  exit 1
fi

render() { # <svg> <size-px> <out>
  rsvg-convert -w "$2" -h "$2" "$1" -o "$3"
}

render "$SRC" 1024 "$MASTER"
echo "rendered assets/branding/app_icon.png"

# Legacy launcher icons keep the full-bleed artwork (background plate included).
for entry in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  density="${entry%%:*}"
  size="${entry##*:}"
  render "$SRC" "$size" "$ANDROID_RES/mipmap-$density/ic_launcher.png"
  echo "rendered mipmap-$density/ic_launcher.png (${size}px)"
done

# Adaptive icons compose foreground over a background colour declared in
# values/ic_launcher_background.xml, so the plate must be dropped here and the
# artwork must stay comfortably inside the central 66 dp safe zone (56/108 of
# the canvas gives balanced breathing room inside the 72 dp visible viewport).
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
python3 - "$SRC" "$TMP/foreground.svg" <<'PY'
import re
import sys

src, dst = sys.argv[1], sys.argv[2]
svg = open(src, encoding="utf-8").read()
art, removed = re.subn(r"<rect[^>]*/>", "", svg)
if not removed:
    sys.exit("no background <rect> found in the logo SVG")
open(dst, "w", encoding="utf-8").write(art)
PY
rsvg-convert "$TMP/foreground.svg" -o "$TMP/foreground.png"
ART_BOX="$("$MAGICK" "$TMP/foreground.png" -format '%@' info:)"
SAFE_ZONE=$((432 * 56 / 108))
"$MAGICK" "$TMP/foreground.png" -crop "$ART_BOX" +repage \
  -resize "${SAFE_ZONE}x${SAFE_ZONE}>" -background none -gravity center \
  -extent 432x432 -strip "$ANDROID_RES/drawable/ic_launcher_foreground.png"
echo "rendered drawable/ic_launcher_foreground.png (${SAFE_ZONE}px artwork in 432px canvas)"

# Sizes mirror ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json.
while read -r name size; do
  render "$SRC" "$size" "$IOS_ICONS/$name"
  # iOS icons must be opaque true-colour PNGs; tiny sizes would otherwise be
  # written as palette PNGs.
  "$MAGICK" "$IOS_ICONS/$name" -alpha off -type TrueColor -strip \
    -define png:color-type=2 "$IOS_ICONS/$name"
done <<'IOS'
Icon-App-20x20@1x.png 20
Icon-App-20x20@2x.png 40
Icon-App-20x20@3x.png 60
Icon-App-29x29@1x.png 29
Icon-App-29x29@2x.png 58
Icon-App-29x29@3x.png 87
Icon-App-40x40@1x.png 40
Icon-App-40x40@2x.png 80
Icon-App-40x40@3x.png 120
Icon-App-60x60@2x.png 120
Icon-App-60x60@3x.png 180
Icon-App-76x76@1x.png 76
Icon-App-76x76@2x.png 152
Icon-App-83.5x83.5@2x.png 167
Icon-App-1024x1024@1x.png 1024
IOS
echo "rendered ios AppIcon.appiconset"
