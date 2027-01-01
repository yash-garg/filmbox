#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "Building Filmbox (release)..."
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN_PATH="$BIN_DIR/FilmboxApp"
BUNDLE_PATH="$ROOT/build/Filmbox.app"
CONTENTS="$BUNDLE_PATH/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

rm -rf "$BUNDLE_PATH"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/Filmbox"
chmod +x "$MACOS_DIR/Filmbox"

cp "$ROOT/Resources/Info.plist" "$CONTENTS/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

# Stamp current git commit & UTC build date into the packaged Info.plist for in-app update checks
BUILD_COMMIT="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || true)"
BUILD_DATE="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
if [ -n "$BUILD_COMMIT" ]; then
  /usr/libexec/PlistBuddy -c "Add :FilmboxBuildCommit string $BUILD_COMMIT" "$CONTENTS/Info.plist" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Set :FilmboxBuildCommit $BUILD_COMMIT" "$CONTENTS/Info.plist"
fi
/usr/libexec/PlistBuddy -c "Add :FilmboxBuildDate string $BUILD_DATE" "$CONTENTS/Info.plist" 2>/dev/null \
  || /usr/libexec/PlistBuddy -c "Set :FilmboxBuildDate $BUILD_DATE" "$CONTENTS/Info.plist"

# Copy SwiftPM resource bundles (fonts + bundled 3D .cube LUTs)
for res in "$BIN_DIR"/*.bundle; do
  if [ -e "$res" ]; then
    cp -R "$res" "$RESOURCES_DIR/"
  fi
done

# Fail loudly if required resource bundles are missing so packaged builds never crash on other Macs
for required in Filmbox_FilmboxApp.bundle Filmbox_FilmboxCore.bundle; do
  if [ ! -d "$RESOURCES_DIR/$required" ]; then
    echo "error: missing required resource bundle $required in $RESOURCES_DIR" >&2
    exit 1
  fi
done

codesign --force --deep --sign - "$BUNDLE_PATH" >/dev/null 2>&1 || true
echo "Bundled: $BUNDLE_PATH"
