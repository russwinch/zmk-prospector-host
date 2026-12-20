#!/bin/sh
# Installs the latest released Prospector Host.app into /Applications and
# opens it, without needing to build it. Fetched with curl on purpose: a
# browser download is quarantined, and the app is not notarised.
set -eu
installed="/Applications/Prospector Host.app"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

curl -fsSL -o "$work/app.zip" \
    https://github.com/russwinch/zmk-prospector-host/releases/latest/download/Prospector-Host.zip
ditto -x -k "$work/app.zip" "$work"
pkill -x ProspectorHost 2>/dev/null || true
rm -rf "$installed"
cp -R "$work/Prospector Host.app" "$installed"
echo "Installed $installed ($(defaults read "$installed/Contents/Info" CFBundleShortVersionString))"
open "$installed"
