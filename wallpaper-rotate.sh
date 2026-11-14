#!/usr/bin/env bash
# Random wallpaper rotation for ii (illogical-impulse) in Hyprland.
#
#   wallpaper-rotate.sh           switch to a random wallpaper now
#   wallpaper-rotate.sh --loop    switch once the ii shell is up, then every
#                                 WALLPAPER_INTERVAL seconds (default 1800 = 30 min)
#
# Picks from WALLPAPER_DIR (default ~/Pictures/Wallpapers), never the current
# one, and applies it through ii's own IPC, so Material You colors are
# regenerated as if picked by hand (Ctrl+Super+T).
# Started from ~/.config/hypr/custom/execs.lua; does nothing outside Hyprland.
# Note: ii's color step also re-themes Plasma's Qt colors (agreed trade-off).
set -uo pipefail

DIR="${WALLPAPER_DIR:-$HOME/Pictures/Wallpapers}"
INTERVAL="${WALLPAPER_INTERVAL:-1800}"
CURRENT_FILE="$HOME/.local/state/quickshell/user/generated/wallpaper/path.txt"

[[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || { echo "not inside Hyprland, doing nothing"; exit 0; }

pick() {
  local current
  current="$(cat "$CURRENT_FILE" 2>/dev/null)"
  find "$DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) -print0 \
    | grep -zvxF -- "$current" | shuf -z -n1 | tr -d '\0'
}

change() {
  local f
  f="$(pick)"
  [[ -n "$f" ]] || { echo "no wallpapers in $DIR"; return 1; }
  echo "$(date '+%F %T') -> $f"
  qs -c ii ipc call wallpapers apply "$f"
}

case "${1:-}" in
  --loop)
    exec 9>"${XDG_RUNTIME_DIR:-/tmp}/ii-wallpaper-rotate.lock"
    flock -n 9 || { echo "already running"; exit 0; }
    for _ in $(seq 60); do qs -c ii ipc show >/dev/null 2>&1 && break; sleep 1; done
    while true; do
      # Stop when this Hyprland session is gone (e.g. after logout).
      hyprctl version >/dev/null 2>&1 || exit 0
      change
      sleep "$INTERVAL"
    done
    ;;
  "") change ;;
  *) sed -n '2,12p' "$0"; exit 2 ;;
esac
