#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VERSION="${1:-0.1.0}"
VERSION="${VERSION#v}"

bash "$ROOT/scripts/bundle-app.sh"

APP_PATH="$ROOT/build/Filmbox.app"
DMG_NAME="Filmbox-${VERSION}-macos-arm64.dmg"
DMG_PATH="$ROOT/build/$DMG_NAME"
STAGE_DIR="$ROOT/build/dmg-stage"

rm -rf "$STAGE_DIR" "$DMG_PATH"
mkdir -p "$STAGE_DIR"

cp -R "$APP_PATH" "$STAGE_DIR/Filmbox.app"
ln -s /Applications "$STAGE_DIR/Applications"

echo "Creating $DMG_NAME..."
hdiutil create \
  -volname "Filmbox" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

rm -rf "$STAGE_DIR"

(cd "$ROOT/build" && shasum -a 256 "$DMG_NAME" > SHA256SUMS.txt)
echo "Packaged: $DMG_PATH"
cat "$ROOT/build/SHA256SUMS.txt"
