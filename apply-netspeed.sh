#!/usr/bin/env bash
# Install the network meter into ii's bar. Idempotent: safe to run again,
# e.g. after "./setup install" overwrote ~/.config/quickshell.
#   apply-netspeed.sh          install / reinstall
#   apply-netspeed.sh --remove take it out again
set -uo pipefail
SRC="$HOME/.local/share/ii-overlay/quickshell/NetworkSpeed.qml"
BAR="$HOME/.config/quickshell/ii/modules/ii/bar"
CONTENT="$BAR/BarContent.qml"
MARK="// [rice-recovery] network meter"

if [[ "${1:-}" == "--remove" ]]; then
  sed -i "/$(printf '%s' "$MARK" | sed 's/[][\/.*^$]/\\&/g')/,+3d" "$CONTENT"
  rm -f "$BAR/NetworkSpeed.qml"
  echo "removed"; exit 0
fi

[[ -f "$CONTENT" ]] || { echo "!! $CONTENT not found (ii layout changed?)"; exit 1; }
cp -f "$SRC" "$BAR/NetworkSpeed.qml"
if grep -qF "$MARK" "$CONTENT"; then
  echo "already in BarContent.qml"
else
  n="$(grep -c '^            Media {$' "$CONTENT")"
  [[ "$n" == 1 ]] || { echo "!! expected exactly one 'Media {' anchor in BarContent.qml, found $n. Not patching."; exit 1; }
  sed -i "s|^            Media {\$|            $MARK\n            NetworkSpeed {\n                visible: root.useShortenedForm < 2\n            }\n\n            Media {|" "$CONTENT"
  echo "inserted before Media in BarContent.qml"
fi
grep -n -A3 -F "$MARK" "$CONTENT"
