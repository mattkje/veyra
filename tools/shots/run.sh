#!/bin/sh
# run.sh "<steps>" <last-shot-name>: run Veyra's UI once in the simulator
# against a fresh copy of the demo apt data, wait for the last picture, and turn
# this run's PNGs into JPEGs for the README.
#
# The real veyra-helper runs beside it, pointed at the copy and with
# fake-apt-get standing in for apt-get, so installs go through the same queue,
# status and log files as on the Apple TV.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
TOP="$(cd "$HERE/../.." && pwd)"
DEV="${SIMDEV:-iPad Pro 11-inch (M5)}"
OUT="$TOP/docs/screenshots"
ROOT="$TOP/build/shots/root"
BIN="$TOP/build/shots/bin"

rm -rf "$ROOT" && mkdir -p "$ROOT" "$BIN" "$OUT"
cp -R "$HERE/demo/" "$ROOT/"
mkdir -p "$ROOT/var/mobile/Library/Veyra/queue"
cp "$HERE/fake-apt-get" "$BIN/apt-get"
sed -e "s#^DIR=.*#DIR=$ROOT/var/mobile/Library/Veyra#" \
    -e "s#^SOURCES=.*#SOURCES=$ROOT/etc/apt/sources.list.d/veyra.list#" \
    -e "s#export PATH=/usr/bin#export PATH=$BIN:/usr/bin#" "$TOP/helper/veyra-helper" > "$BIN/veyra-helper"

# launchd's QueueDirectories, by polling.
( while :; do [ -n "$(ls "$ROOT/var/mobile/Library/Veyra/queue")" ] && sh "$BIN/veyra-helper"; sleep 0.3; done ) &
LOOP=$!
trap 'kill $LOOP 2>/dev/null' EXIT

rm -f "$OUT/$2.png"
SIMCTL_CHILD_VY_STEPS="$1" SIMCTL_CHILD_VY_OUT="$OUT" SIMCTL_CHILD_VEYRA_ROOT="$ROOT" \
  xcrun simctl launch --terminate-running-process "$DEV" io.github.mattkje.veyra.shots >/dev/null
i=0; until [ -f "$OUT/$2.png" ] || [ $i -ge 60 ]; do sleep 1; i=$((i+1)); done
sleep 1
for f in "$OUT"/*.png; do [ -f "$f" ] || continue; sips -s format jpeg -s formatOptions 85 "$f" --out "${f%.png}.jpg" >/dev/null && rm "$f"; done
ls -l "$OUT/$2.jpg"
