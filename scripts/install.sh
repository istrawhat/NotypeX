#!/usr/bin/env bash
# Builds Echo, installs it to /Applications (or ~/Applications), and launches it.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-app.sh release

DEST="/Applications"
[[ -w "$DEST" ]] || { DEST="$HOME/Applications"; mkdir -p "$DEST"; }

pkill -x Echo 2>/dev/null || true
sleep 0.5
rm -rf "$DEST/Echo.app"
cp -R build/Echo.app "$DEST/Echo.app"
open "$DEST/Echo.app"

echo "Installed and launched $DEST/Echo.app"
