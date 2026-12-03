#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_INPUT="${1:-$ROOT_DIR/build/NaiwaPointer.app}"
DMG_OUTPUT="${2:-}"
BG_IMAGE="$ROOT_DIR/scripts/dmg_background.png"
VOLUME_NAME="Naiwa Pointer"

if [ ! -d "$APP_INPUT" ]; then
  echo "==> App not found at $APP_INPUT, building via scripts/build_app.sh..."
  "$ROOT_DIR/scripts/build_app.sh"
fi
if ! lipo "$APP_INPUT/Contents/MacOS/NaiwaPointer" -verify_arch arm64 x86_64; then
  echo "Error: The app executable must contain arm64 and x86_64 slices" >&2
  exit 1
fi

if [ -z "$DMG_OUTPUT" ]; then
  RELEASE_VERSION="$(plutil -extract CFBundleShortVersionString raw -o - "$APP_INPUT/Contents/Info.plist")"
  if [[ ! "$RELEASE_VERSION" =~ ^(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,3})$ ]]; then
    echo "Error: Expected a three-component version in the app's Info.plist" >&2
    exit 1
  fi
  DMG_OUTPUT="$ROOT_DIR/build/NaiwaPointer-${RELEASE_VERSION}-universal.dmg"
fi

if [ ! -f "$BG_IMAGE" ]; then
  echo "Error: Missing DMG background image at $BG_IMAGE" >&2
  exit 1
fi

STAGING_DIR="$(mktemp -d /tmp/naiwa_dmg_stage.XXXXXX)"
RW_DMG="$(mktemp -u /tmp/naiwa_rw.XXXXXX).dmg"
MOUNT_POINT="/Volumes/$VOLUME_NAME"

cleanup() {
  if [ -d "$MOUNT_POINT" ]; then
    hdiutil detach "$MOUNT_POINT" -quiet -force 2>/dev/null || true
  fi
  rm -rf "$STAGING_DIR" "$RW_DMG"
}
trap cleanup EXIT

echo "==> Staging $APP_INPUT..."
# Use ditto to preserve Developer ID code signatures, symlinks, and extended attributes
ditto "$APP_INPUT" "$STAGING_DIR/NaiwaPointer.app"
chmod 755 "$STAGING_DIR"

mkdir -p "$STAGING_DIR/.background"
cp "$BG_IMAGE" "$STAGING_DIR/.background/background.png"

# Copy app icon as mounted volume icon
if [ -f "$APP_INPUT/Contents/Resources/AppIcon.icns" ]; then
  cp "$APP_INPUT/Contents/Resources/AppIcon.icns" "$STAGING_DIR/.VolumeIcon.icns"
fi

# Calculate image size with generous headroom for .DS_Store and Finder metadata
APP_KB=$(du -sk "$STAGING_DIR" | awk '{print $1}')
DMG_MB=$(( (APP_KB / 1024) + 32 ))

echo "==> Creating temporary read-write DMG (${DMG_MB}MB)..."
hdiutil create \
  -srcfolder "$STAGING_DIR" \
  -volname "$VOLUME_NAME" \
  -fs HFS+ \
  -fsargs "-c c=64,a=16,e=16" \
  -format UDRW \
  -size "${DMG_MB}m" \
  "$RW_DMG" >/dev/null

# Ensure no stale volume with the same name is mounted
if [ -d "$MOUNT_POINT" ]; then
  hdiutil detach "$MOUNT_POINT" -quiet -force || true
fi

echo "==> Mounting read-write DMG to configure Finder window layout..."
DEVICE=$(hdiutil attach -readwrite -noverify -noautoopen "$RW_DMG" | awk '/Apple_HFS/ {print $1; exit}')
sleep 1

# Mark custom volume icon attribute if SetFile is available
if command -v SetFile >/dev/null 2>&1 && [ -f "$MOUNT_POINT/.VolumeIcon.icns" ]; then
  SetFile -c icnC "$MOUNT_POINT/.VolumeIcon.icns" || true
  SetFile -a C "$MOUNT_POINT" || true
fi
chflags hidden "$MOUNT_POINT/.background" 2>/dev/null || true

# Apply pixel-calibrated 600x380 Finder layout matching scripts/dmg_background.png (1200x760 @ 144 DPI)
osascript <<EOF
tell application "Finder"
  tell disk "$VOLUME_NAME"
    make new alias file at it to POSIX file "/Applications" with properties {name:"Applications"}
  end tell
end tell
EOF

# Explicitly embed the native macOS /Applications folder icon onto the alias so macOS 26 Tahoe
# Finder always renders the crisp blue folder icon inside custom-background DMGs (never a dashed box).
swift -e '
import AppKit
let icon = NSWorkspace.shared.icon(forFile: "/Applications")
let ok = NSWorkspace.shared.setIcon(icon, forFile: "/Volumes/Naiwa Pointer/Applications", options: [])
print("==> Embedded /Applications icon:", ok)
'

osascript <<EOF
tell application "Finder"
  tell disk "$VOLUME_NAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 800, 528}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 84
    set text size of viewOptions to 12
    set shows icon preview of viewOptions to false
    set background picture of viewOptions to file ".background:background.png"
    set position of item "NaiwaPointer.app" of container window to {120, 198}
    set position of item "Applications" of container window to {480, 198}
    close
    open
    update without registering applications
    delay 2
    close
  end tell
end tell
EOF

sync
sleep 1

echo "==> Detaching and compressing final DMG..."
hdiutil detach "$DEVICE" -quiet

mkdir -p "$(dirname "$DMG_OUTPUT")"
rm -f "$DMG_OUTPUT"
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$DMG_OUTPUT" >/dev/null

echo "==> Done! Custom DMG ready at: $DMG_OUTPUT"
echo "    Tip: To sign your DMG with Developer ID:"
echo "    codesign --force --sign \"Developer ID Application: ...\" \"$DMG_OUTPUT\""
