#!/usr/bin/env bash
# Builds NotypeX with SwiftPM and wraps it in a signed .app bundle (no Xcode needed).
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/NotypeX.app"

# Native build system: the new default (swift-build) fails without full Xcode.
SWIFTPM=(--build-system native -c "$CONFIG")
swift build "${SWIFTPM[@]}"
BIN="$(swift build "${SWIFTPM[@]}" --show-bin-path 2>/dev/null)/Echo"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/NotypeX"

# App icon: Assets/AppIcon-1024.png (from scripts/make-icon.swift) → .icns
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
    sips -z $s $s Assets/AppIcon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s * 2)) $((s * 2)) Assets/AppIcon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>NotypeX</string>
    <key>CFBundleDisplayName</key><string>NotypeX</string>
    <!-- Keeps the original Echo ID so permissions, settings and history carry over. -->
    <key>CFBundleIdentifier</key><string>app.echo.Echo</string>
    <key>CFBundleExecutable</key><string>NotypeX</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.11.1</string>
    <key>CFBundleVersion</key><string>13</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
    <key>LSArchitecturePriority</key><array><string>arm64</string></array>
    <key>NSMicrophoneUsageDescription</key><string>NotypeX listens while you hold the dictation key.</string>
    <key>NSSpeechRecognitionUsageDescription</key><string>NotypeX transcribes your speech on-device.</string>
</dict>
</plist>
PLIST

# Sign with a stable identity so macOS keeps NotypeX's permissions across rebuilds:
# $SIGN_IDENTITY if given, else the local one from scripts/setup-signing.sh, else ad-hoc
# (ad-hoc builds lose Microphone/Accessibility on every rebuild).
if [[ -z "${SIGN_IDENTITY:-}" ]] && security find-identity -p codesigning | grep -q "Echo Local Signing"; then
    SIGN_IDENTITY="Echo Local Signing"
fi
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
echo "Signed with: ${SIGN_IDENTITY:-ad-hoc (permissions reset on every rebuild; run scripts/setup-signing.sh once)}"

echo "Built $APP"
