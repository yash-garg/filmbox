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
FRAMEWORKS_DIR="$CONTENTS/Frameworks"
RESOURCES_DIR="$CONTENTS/Resources"

rm -rf "$BUNDLE_PATH"
mkdir -p "$MACOS_DIR" "$FRAMEWORKS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/Filmbox"
chmod +x "$MACOS_DIR/Filmbox"

cp "$ROOT/Resources/Info.plist" "$CONTENTS/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

# Stamp monotonic CFBundleVersion (git commit count) & optional short version for Sparkle
BUILD_NUMBER="$(git -C "$ROOT" rev-list --count HEAD 2>/dev/null || echo 1)"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$CONTENTS/Info.plist"
if [ -n "${FILMBOX_SHORT_VERSION:-}" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $FILMBOX_SHORT_VERSION" "$CONTENTS/Info.plist"
fi

# Embed Sparkle.framework (preserving symlinks)
SPARKLE_SRC=""
for candidate in \
  "$BIN_DIR/Sparkle.framework" \
  "$ROOT/.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
do
  if [ -d "$candidate" ]; then
    SPARKLE_SRC="$candidate"
    break
  fi
done

if [ -z "$SPARKLE_SRC" ]; then
  echo "error: Sparkle.framework not found in $BIN_DIR or .build/artifacts" >&2
  exit 1
fi
cp -R "$SPARKLE_SRC" "$FRAMEWORKS_DIR/Sparkle.framework"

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

# Ad-hoc sign main app bundle without --deep so Sparkle 2's nested XPC/Updater.app signatures stay intact
codesign --force --sign - "$BUNDLE_PATH"
echo "Bundled: $BUNDLE_PATH (build $BUILD_NUMBER)"
