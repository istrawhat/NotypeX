#!/usr/bin/env bash
# Builds Echo and packages it for sharing:
#   dist/Echo-<version>.dmg  drag-to-Applications disk image
#   dist/Echo-<version>.zip  the same app as a zip, for chat apps that block .dmg
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-app.sh release

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" build/Echo.app/Contents/Info.plist)
STAGE="build/dmg"
DMG="dist/Echo-$VERSION.dmg"
ZIP="dist/Echo-$VERSION.zip"

rm -rf "$STAGE"
mkdir -p "$STAGE" dist
cp -R build/Echo.app "$STAGE/"
cp THIRD_PARTY_NOTICES.md "$STAGE/Third-Party Notices.txt"
ln -s /Applications "$STAGE/Applications"

cat > "$STAGE/Read Me First.txt" <<EOF
Echo $VERSION: push-to-talk dictation for Mac (বাংলা + English)

INSTALL
1. Drag Echo into the Applications folder.
2. Open Echo. The first time, macOS says it can't verify the app
   (Echo isn't registered with Apple yet). Click Done, then open
   System Settings → Privacy & Security, scroll down, and click
   "Open Anyway" next to Echo.
3. Follow Echo's setup window: allow Microphone and Accessibility.
   Optionally paste your own Claude API key for AI cleanup and
   accurate বাংলা spelling.

USE
Hold the hotkey (Fn by default; change it in Settings), speak, let go.
The text appears wherever you're typing.

REQUIREMENTS
Mac with Apple silicon (M1 or later), macOS 26 or later.

Your API keys stay in your own Mac's Keychain. None are included in this app.
EOF

rm -f "$DMG" "$ZIP"
hdiutil create -volname "Echo $VERSION" -srcfolder "$STAGE" -ov -format UDZO -quiet "$DMG"
ditto -c -k --keepParent build/Echo.app "$ZIP"

if security find-identity -p codesigning | grep -q "Echo Local Signing"; then
    codesign --force --sign "Echo Local Signing" "$DMG"
fi

echo "Created:"
du -h "$DMG" "$ZIP"
