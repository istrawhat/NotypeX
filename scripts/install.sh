#!/usr/bin/env bash
# Builds NotypeX, installs it to /Applications (or ~/Applications), and launches it.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-app.sh release

DEST="/Applications"
[[ -w "$DEST" ]] || { DEST="$HOME/Applications"; mkdir -p "$DEST"; }

pkill -x NotypeX 2>/dev/null || true
pkill -x Echo 2>/dev/null || true
sleep 0.5
rm -rf "$DEST/NotypeX.app"
cp -R build/NotypeX.app "$DEST/NotypeX.app"
# Never move an app with this bundle ID to the Trash: cleaner tools (AppCleaner SmartDelete)
# then trash its settings, API keys and models as well.
open "$DEST/NotypeX.app"

echo "Installed and launched $DEST/NotypeX.app"
