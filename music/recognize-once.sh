#!/bin/bash
# [rice-recovery] One recognition attempt for the "Nearby music" service (NearbyMusic.qml).
# Source of truth: ~/.local/share/ii-overlay/music/recognize-once.sh
#   match     -> prints the Shazam JSON line, exit 0
#   no match  -> prints nothing, exit 2 (listened for the whole window)
#   error     -> exit 1 (songrec missing / audio device not found)

WINDOW=20            # max seconds to listen for this attempt
INTERVAL=3           # seconds between Shazam requests within the attempt
SOURCE_TYPE="input"  # input | monitor
DEVICE=""            # explicit source name, overrides SOURCE_TYPE

while getopts "w:i:s:d:" opt; do
  case $opt in
    w) WINDOW=$OPTARG ;;
    i) INTERVAL=$OPTARG ;;
    s) SOURCE_TYPE=$OPTARG ;;
    d) DEVICE=$OPTARG ;;
    *) exit 1 ;;
  esac
done

command -v songrec >/dev/null 2>&1 || exit 1

if [ -z "$DEVICE" ]; then
  case "$SOURCE_TYPE" in
    monitor) DEVICE="$(pactl get-default-sink).monitor" ;;
    input)   DEVICE="$(pactl get-default-source)" ;;
    *) exit 1 ;;
  esac
fi
pactl list short sources | awk '{print $2}' | grep -qxF "$DEVICE" || exit 1

OUT=$(mktemp /tmp/songrec_once_XXXXXX)
PID=""
cleanup() {
  [ -n "$PID" ] && kill "$PID" 2>/dev/null
  rm -f "$OUT"
}
trap cleanup EXIT
trap 'exit 143' TERM INT HUP   # make sure cleanup runs when the shell stops us

# `songrec recognize` keeps listening until it gets a match, so bound it with timeout.
timeout --kill-after=2 "$WINDOW" songrec recognize -d "$DEVICE" -i "$INTERVAL" --json > "$OUT" 2>/dev/null &
PID=$!
wait "$PID"
STATUS=$?
PID=""

if [ "$STATUS" -eq 0 ] && grep -m1 -E '"matches": ?\[\{' "$OUT"; then
  exit 0
fi
exit 2
