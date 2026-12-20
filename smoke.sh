#!/bin/sh
# CI check of the built app: runs it for a few seconds sending to a file in
# place of the dongle (--pretend: it never opens a serial port), checks every
# kind of line arrived, and takes a screenshot of its menu's view.
#   ./smoke.sh <folder for the screenshots>
set -eu
cd "$(dirname "$0")"
shots="$1"
mkdir -p "$shots"
feed="$(mktemp)"
app="build/Prospector Host.app/Contents/MacOS/ProspectorHost"

"$app" --pretend "$feed" --quit-after 8 &
pid=$!
sleep 6
screencapture -x "$shots/menu.png" || echo "no screenshot"
wait "$pid"

echo "--- what it sent:"
head -20 "$feed"
for kind in T V A I M B; do
    grep -q "^$kind " "$feed" || { echo "FAILED: no $kind line" >&2; exit 1; }
done
# the time, every second
[ "$(grep -c '^T ' "$feed")" -ge 4 ] || { echo "FAILED: the time wasn't sent each second" >&2; exit 1; }
echo "smoke run passed"
