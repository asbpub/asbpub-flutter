#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP_SRC="${1:-$REPO_ROOT/build/macos/Build/Products/Release/asbpub_app.app}"
OUT_DIR="${2:-$REPO_ROOT/dist}"
ICONSET_SRC="$REPO_ROOT/macos/Runner/Assets.xcassets/AppIcon.appiconset"
BG_1X="$REPO_ROOT/macos/installer/dmg_background.png"
BG_2X="$REPO_ROOT/macos/installer/dmg_background@2x.png"
SETTINGS="$REPO_ROOT/macos/installer/dmg_settings.py"

if [[ ! -d "$APP_SRC" ]]; then
  echo "ERROR: App bundle not found at $APP_SRC" >&2
  exit 1
fi

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

mkdir -p "$OUT_DIR"

# 1. Stage app bundle with branded display filename
cp -R "$APP_SRC" "$STAGE/AsbPub.app"

# 2. Build macOS volume icon (.icns) from existing AppIcon.appiconset PNGs
ICONSET="$STAGE/AsbPub.iconset"
mkdir -p "$ICONSET"
cp "$ICONSET_SRC/app_icon_16.png"   "$ICONSET/icon_16x16.png"
cp "$ICONSET_SRC/app_icon_32.png"   "$ICONSET/icon_16x16@2x.png"
cp "$ICONSET_SRC/app_icon_32.png"   "$ICONSET/icon_32x32.png"
cp "$ICONSET_SRC/app_icon_64.png"   "$ICONSET/icon_32x32@2x.png"
cp "$ICONSET_SRC/app_icon_128.png"  "$ICONSET/icon_128x128.png"
cp "$ICONSET_SRC/app_icon_256.png"  "$ICONSET/icon_128x128@2x.png"
cp "$ICONSET_SRC/app_icon_256.png"  "$ICONSET/icon_256x256.png"
cp "$ICONSET_SRC/app_icon_512.png"  "$ICONSET/icon_256x256@2x.png"
cp "$ICONSET_SRC/app_icon_512.png"  "$ICONSET/icon_512x512.png"
cp "$ICONSET_SRC/app_icon_1024.png" "$ICONSET/icon_512x512@2x.png"
iconutil -c icns "$ICONSET" -o "$STAGE/AsbPub.icns"

# 3. Combine 1x + 2x backgrounds into a single HiDPI Retina TIFF for Finder
tiffutil -cathidpicheck "$BG_1X" "$BG_2X" -out "$STAGE/dmg_background.tiff"

# 4. Build branded compressed DMG
rm -f "$OUT_DIR/asbpub-macos.dmg" "$OUT_DIR/asbpub-macos.dmg.sha256"
dmgbuild -s "$SETTINGS" \
  -D app_path="$STAGE/AsbPub.app" \
  -D background="$STAGE/dmg_background.tiff" \
  -D volume_icon="$STAGE/AsbPub.icns" \
  "نشر اسب" \
  "$OUT_DIR/asbpub-macos.dmg"

(cd "$OUT_DIR" && shasum -a 256 "asbpub-macos.dmg" > "asbpub-macos.dmg.sha256")
echo "Built $OUT_DIR/asbpub-macos.dmg"
