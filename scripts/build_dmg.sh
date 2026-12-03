#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_INPUT="${1:-$ROOT_DIR/build/NaiwaPointer.app}"
DMG_OUTPUT="${2:-}"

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

bash "$ROOT_DIR/scripts/ci/package_dmg.sh" "$APP_INPUT" "$DMG_OUTPUT"

echo "==> Done! Custom DMG ready at: $DMG_OUTPUT"
echo "    Tip: To sign your DMG with Developer ID:"
echo "    codesign --force --sign \"Developer ID Application: ...\" \"$DMG_OUTPUT\""
