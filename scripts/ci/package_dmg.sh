#!/usr/bin/env bash
set -euo pipefail

TOOLS_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_INPUT="$1"
DMG="$2"
WORK_DIR="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/naiwa-dmg.XXXXXX")"
STAGING="$WORK_DIR/staging"
RW_DMG="$WORK_DIR/layout.dmg"
RW_MOUNT="$WORK_DIR/mount"

cleanup() {
  local result=$?
  trap - EXIT
  if [[ -d "$RW_MOUNT" ]]; then
    hdiutil detach "$RW_MOUNT" -quiet 2>/dev/null || \
      hdiutil detach "$RW_MOUNT" -quiet -force 2>/dev/null || true
    # Keep recursive cleanup away from the image if both detach attempts failed.
    if [[ -d "$RW_MOUNT" ]] && ! rmdir "$RW_MOUNT"; then
      echo "Could not remove DMG mountpoint at $RW_MOUNT" >&2
      exit 1
    fi
  fi
  rm -rf "$WORK_DIR"
  exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo '==> Staging DMG contents'
mkdir -p "$STAGING/.background"
# Preserve the app's code signature, symlinks, and extended attributes.
ditto "$APP_INPUT" "$STAGING/NaiwaPointer.app"
swift - "$STAGING/Applications" <<'SWIFT'
import Foundation
import AppKit

let dest = URL(fileURLWithPath: CommandLine.arguments[1])
let target = URL(fileURLWithPath: "/Applications", isDirectory: true)
let data = try target.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil)
try URL.writeBookmarkData(data, to: dest)
let workspace = NSWorkspace.shared
guard workspace.setIcon(workspace.icon(forFile: target.path), forFile: dest.path, options: []) else {
    FileHandle.standardError.write(Data("Could not set the Applications alias icon\n".utf8))
    exit(1)
}
SWIFT
cp "$TOOLS_DIR/../dmg_background.png" "$STAGING/.background/background.png"
cp "$APP_INPUT/Contents/Resources/AppIcon.icns" "$STAGING/.VolumeIcon.icns"
chmod -R a+rX "$STAGING"

echo '==> Writing Finder layout on the read-write DMG'
hdiutil create -volname 'Naiwa Pointer' -srcfolder "$STAGING" \
  -format UDRW -fs HFS+ -ov "$RW_DMG" >/dev/null
mkdir "$RW_MOUNT"
hdiutil attach "$RW_DMG" -readwrite -noverify -nobrowse -noautoopen -mountpoint "$RW_MOUNT" -quiet
chflags hidden "$RW_MOUNT/.background" "$RW_MOUNT/.VolumeIcon.icns"
if command -v SetFile >/dev/null 2>&1; then
  SetFile -a V "$RW_MOUNT/.background" "$RW_MOUNT/.VolumeIcon.icns"
  SetFile -a C "$RW_MOUNT"
fi
python3 "$TOOLS_DIR/dmg_layout.py" "$RW_MOUNT"
hdiutil detach "$RW_MOUNT" -quiet
if [[ -d "$RW_MOUNT" ]]; then
  rmdir "$RW_MOUNT"
fi

echo '==> Compressing final DMG'
mkdir -p "$(dirname "$DMG")"
hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -ov -o "$DMG" >/dev/null
