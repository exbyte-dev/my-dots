#!/usr/bin/env bash
# Redesigned ii bar: floating pill "islands", clock + date in the exact centre,
# workspaces, system load and media on the left, no window title. The top-left button is a
# Claude Code menu (ClaudeCodeButton.qml) instead of ii's Gemini sidebar button.
# Idempotent: safe to run again, e.g. after "./setup install" overwrote ~/.config/quickshell.
#   apply/bar-layout.sh          install / update
#   apply/bar-layout.sh --remove back to ii's stock bar
# Copies quickshell/OverlayBarContent.qml and ClaudeCodeButton.qml next to ii's BarContent.qml
# and points Bar.qml at the first. ii's own BarContent.qml is not touched (apply/netspeed.sh still
# patches it, so --remove gives the stock bar with the meter).
# Needs NetworkSpeed.qml, OverlaySettings and OverlayMedia/NearbyMusic (apply/netspeed.sh,
# apply/settings.sh, apply/music.sh).
set -uo pipefail
SRC="$HOME/.local/share/ii-overlay/quickshell/OverlayBarContent.qml"
BAR="${II_BAR_DIR:-$HOME/.config/quickshell/ii/modules/ii/bar}"
BARQML="$BAR/Bar.qml"
DEST="$BAR/OverlayBarContent.qml"
CLAUDE_SRC="$HOME/.local/share/ii-overlay/quickshell/ClaudeCodeButton.qml"
CLAUDE_DEST="$BAR/ClaudeCodeButton.qml"
PRIVACY_SRC="$HOME/.local/share/ii-overlay/quickshell/PrivacyIndicator.qml"   # mic / camera in use
PRIVACY_DEST="$BAR/PrivacyIndicator.qml"
STOCK="                    BarContent {"
OURS="                    OverlayBarContent { // [rice-recovery] bar redesign v1"

[[ -f "$BARQML" ]] || { echo "!! $BARQML not found (ii layout changed?)"; exit 1; }

swap() { # swap FROM TO: replace the one line equal to FROM with TO in Bar.qml
  python3 -I - "$BARQML" "$1" "$2" <<'PY'
import sys
path, old, new = sys.argv[1:4]
lines = open(path).read().split("\n")
if lines.count(new) == 1:
    sys.exit(0)
if lines.count(old) != 1:
    sys.exit(f"!! Bar.qml: expected exactly one line {old.strip()!r}, found {lines.count(old)}. Not patching.")
lines[lines.index(old)] = new
open(path, "w").write("\n".join(lines))
PY
}

if [[ "${1:-}" == "--remove" ]]; then
  swap "$OURS" "$STOCK" || exit 1   # Bar.qml first, so it never names a missing file
  rm -f "$DEST" "$CLAUDE_DEST" "$PRIVACY_DEST"
  echo "Bar.qml: stock bar restored"
  exit 0
fi

[[ -f "$BAR/NetworkSpeed.qml" ]] || { echo "!! $BAR/NetworkSpeed.qml missing: run apply/netspeed.sh first"; exit 1; }
[[ -f "$BAR/OverlayMedia.qml" && -f "$BAR/../../../services/NearbyMusic.qml" ]] || { echo "!! OverlayMedia.qml / NearbyMusic.qml missing: run apply/music.sh first"; exit 1; }
cp -f "$CLAUDE_SRC" "$CLAUDE_DEST"  # the files first, so nothing ever names a missing file
cp -f "$PRIVACY_SRC" "$PRIVACY_DEST"
cp -f "$SRC" "$DEST"
swap "$STOCK" "$OURS" || exit 1
command -v claude >/dev/null 2>&1 || echo "note: claude (Claude Code) isn't installed; its menu opens but sessions won't start"
echo "Bar.qml: redesigned bar in place"
