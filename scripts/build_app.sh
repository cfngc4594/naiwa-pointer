#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="NaiwaPointer"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/${APP_NAME}.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

echo "==> Generating macOS App Icon..."
mkdir -p "$BUILD_DIR"

python3 - "$ROOT_DIR/Sources/NaiwaPointer/Resources/Cursors/naiwa_arrow.png" "$BUILD_DIR/AppIcon.icns" "$BUILD_DIR/AppIcon_preview.png" << 'PYEOF'
import sys, math
from PIL import Image, ImageDraw, ImageFilter

src_path, out_icns, out_preview = sys.argv[1], sys.argv[2], sys.argv[3]
mascot = Image.open(src_path).convert("RGBA")

# Full-bleed 1024x1024 icon so macOS 26 Tahoe applies its native Liquid Glass squircle cleanly (no gray double-box!)
S = 1024
base = Image.new("RGBA", (S, S), (0, 0, 0, 255))
px = base.load()

# Rich studio dark charcoal-indigo radial backdrop with a warm golden spotlight behind Naiwa
cx, cy = S * 0.50, S * 0.44
max_d = S * 0.78
for y in range(S):
    ty = y / (S - 1)
    for x in range(S):
        d = math.hypot(x - cx, y - cy) / max_d
        glow = max(0.0, 1.0 - d * d) ** 1.8
        # Deep velvety slate base + subtle top-down light + warm golden halo behind Naiwa
        r = int(min(255, 22 + 12 * (1 - ty) + 46 * glow))
        g = int(min(255, 25 + 13 * (1 - ty) + 38 * glow))
        b = int(min(255, 33 + 15 * (1 - ty) + 22 * glow))
        px[x, y] = (r, g, b, 255)

# Soft grounded contact shadow under Naiwa's feet
shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
sd = ImageDraw.Draw(shadow)
sd.ellipse([int(S * 0.31), int(S * 0.80), int(S * 0.73), int(S * 0.89)], fill=(0, 0, 0, 135))
shadow = shadow.filter(ImageFilter.GaussianBlur(radius=28))
base.alpha_composite(shadow)

# Soft drop shadow behind the mascot itself for 3D depth
ms = int(S * 0.80)
mascot_resized = mascot.resize((ms, ms), Image.Resampling.LANCZOS)
ox = (S - ms) // 2 + 8
oy = (S - ms) // 2 + 10

alpha = mascot_resized.split()[3]
drop = Image.new("RGBA", (S, S), (0, 0, 0, 0))
drop_mask = Image.new("L", (S, S), 0)
drop_mask.paste(alpha, (ox, oy + 18))
drop.paste((0, 0, 0, 110), (0, 0), drop_mask)
drop = drop.filter(ImageFilter.GaussianBlur(radius=24))
base.alpha_composite(drop)

# Composite crisp 3D Naiwa mascot
base.alpha_composite(mascot_resized, (ox, oy))

base.save(out_preview, "PNG")
base.save(out_icns, format="ICNS", sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])
PYEOF

echo "==> Building Swift release binary..."
cd "$ROOT_DIR"
mkdir -p "$BUILD_DIR/bin"
BIN_PATH="$BUILD_DIR/bin/$APP_NAME"
SDK_PATH="$(xcrun --show-sdk-path)"

swiftc -O -parse-as-library \
    -target arm64-apple-macosx14.0 \
    -sdk "$SDK_PATH" \
    -module-cache-path /tmp/swift-module-cache \
    -framework SwiftUI \
    -framework AppKit \
    -framework CoreGraphics \
    -framework UniformTypeIdentifiers \
    "$ROOT_DIR/Sources/NaiwaPointer/Core/"*.swift \
    "$ROOT_DIR/Sources/NaiwaPointer/UI/"*.swift \
    "$ROOT_DIR/Sources/NaiwaPointer/App/"*.swift \
    -o "$BIN_PATH"

echo "==> Assembling ${APP_NAME}.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR/Cursors"

cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
cp "$BUILD_DIR/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
cp "$ROOT_DIR/Sources/NaiwaPointer/Resources/Cursors/"*.png "$RESOURCES_DIR/Cursors/"

cat > "$CONTENTS/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>奶蛙光标</string>
    <key>CFBundleExecutable</key>
    <string>NaiwaPointer</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.naiwa.pointer</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>NaiwaPointer</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
PLIST

echo "==> Ad-hoc code signing..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Done! App bundle ready at: $APP_BUNDLE"
