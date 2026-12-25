#!/usr/bin/env bash
# Builds NotypeX and packages it for sharing:
#   dist/NotypeX-<version>.dmg  drag-to-Applications disk image
#   dist/NotypeX-<version>.zip  the same app as a zip, for chat apps that block .dmg
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-app.sh release

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" build/NotypeX.app/Contents/Info.plist)
STAGE="build/dmg"
DMG="dist/NotypeX-$VERSION.dmg"
ZIP="dist/NotypeX-$VERSION.zip"

rm -rf "$STAGE"
mkdir -p "$STAGE" dist
cp -R build/NotypeX.app "$STAGE/"
cp THIRD_PARTY_NOTICES.md "$STAGE/Third-Party Notices.txt"
ln -s /Applications "$STAGE/Applications"

cat > "$STAGE/Read Me First.txt" <<EOF
NotypeX $VERSION: push-to-talk dictation for Mac (বাংলা + English)

INSTALL
1. Drag NotypeX into the Applications folder.
2. Open NotypeX. The first time, macOS says it can't verify the app
   (NotypeX isn't registered with Apple yet). Click Done, then open
   System Settings → Privacy & Security, scroll down, and click
   "Open Anyway" next to NotypeX.
3. Follow NotypeX's setup window: allow Microphone and Accessibility.
   Optionally paste your own Claude API key for AI cleanup and
   accurate বাংলা spelling.

USE
Hold the hotkey (Fn by default; change it in Settings), speak, let go.
The text appears wherever you're typing.

REQUIREMENTS
Mac with Apple silicon (M1 or later), macOS 26 or later.

Your API keys stay in a private file on your own Mac. None are included in this app.
EOF

rm -f "$DMG" "$ZIP"
hdiutil create -volname "NotypeX $VERSION" -srcfolder "$STAGE" -ov -format UDZO -quiet "$DMG"
ditto -c -k --keepParent build/NotypeX.app "$ZIP"

if security find-identity -p codesigning | grep -q "Echo Local Signing"; then
    codesign --force --sign "Echo Local Signing" "$DMG"
fi

echo "Created:"
du -h "$DMG" "$ZIP"
