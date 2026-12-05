#!/usr/bin/env bash
# Random wallpaper rotation (and the random clock quote) for ii in Hyprland.
#
#   wallpaper-rotate.sh           switch to a random wallpaper now
#   wallpaper-rotate.sh --loop    switch once the ii shell is up, then keep
#                                 rotating as set in Settings > Extras
#
# Settings (~/.config/illogical-impulse/overlay.json, read every 30 s;
# a wallpaper picked by hand gets its new quote within 2 s):
#   wallpaperRotation.enable           on/off (default on)
#   wallpaperRotation.intervalMinutes  minutes between changes (default 30)
# Picks from WALLPAPER_DIR (default ~/Pictures/Wallpapers), never the current
# one, and applies it through ii's own IPC, so Material You colors are
# regenerated as if picked by hand (Ctrl+Super+T).
# Started from ~/.config/hypr/custom/execs.lua; does nothing outside Hyprland.
# Note: ii's color step also re-themes Plasma's Qt colors (agreed trade-off).
set -uo pipefail

DIR="${WALLPAPER_DIR:-$HOME/Pictures/Wallpapers}"
SETTINGS="$HOME/.config/illogical-impulse/overlay.json"
CURRENT_FILE="$HOME/.local/state/quickshell/user/generated/wallpaper/path.txt"
TICK=30   # settings, rotation timer, hourly/daily quotes
FAST=2    # check for a wallpaper picked by hand

[[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || { echo "not inside Hyprland, doing nothing"; exit 0; }

setting() { jq -r "$1" "$SETTINGS" 2>/dev/null || echo "$2"; }
enabled()  { [[ "$(setting '.wallpaperRotation.enable // true' true)" == true ]]; }
interval() {
  local m; m="$(setting '.wallpaperRotation.intervalMinutes // 30' 30)"
  [[ "$m" =~ ^[0-9]+$ && "$m" -ge 1 ]] || m=30
  echo $(( m * 60 ))
}

pick() {
  local current
  current="$(cat "$CURRENT_FILE" 2>/dev/null)"
  find "$DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) -print0 \
    | grep -zvxF -- "$current" | shuf -z -n1 | tr -d '\0'
}

QUOTE="$HOME/.local/share/ii-overlay/bin/quote.sh"
quote_mode() { setting '.quotes.changeWith // 0' 0; }   # 0: with wallpaper, 1: hourly, 2: daily
current_path() { cat "$CURRENT_FILE" 2>/dev/null; }
last_path=""; last_quote=0; last_quote_day=""
quote_now() { "$QUOTE" >/dev/null 2>&1; last_quote=$(date +%s); last_quote_day=$(date +%F); }

change() {
  local f
  f="$(pick)"
  [[ -n "$f" ]] || { echo "no wallpapers in $DIR"; return 1; }
  echo "$(date '+%F %T') -> $f"
  qs -c ii ipc call wallpapers apply "$f"
  # Wait (max 10 s) until ii has recorded the new wallpaper, then a new quote.
  for _ in $(seq 20); do [[ "$(current_path)" == "$f" ]] && break; sleep 0.5; done
  last_path="$(current_path)"
  [[ "$(quote_mode)" == 0 ]] && quote_now
  return 0
}

case "${1:-}" in
  --loop)
    exec 9>"${XDG_RUNTIME_DIR:-/tmp}/ii-wallpaper-rotate.lock"
    flock -n 9 || { echo "already running"; exit 0; }
    for _ in $(seq 60); do qs -c ii ipc show >/dev/null 2>&1 && break; sleep 1; done
    last_path="$(current_path)"
    if enabled; then change; fi
    # Fresh quote at login unless change() just did one.
    (( last_quote == 0 )) && quote_now
    elapsed=0; fast=0
    # Every FAST s: has the wallpaper changed by hand (Ctrl+Super+T)? Only reads
    # one small file. Every TICK s: settings, rotation timer, hourly/daily quotes.
    # 9>&-: the sleep must not inherit the lock, or a killed loop leaves it held.
    while sleep "$FAST" 9>&-; do
      p="$(< "$CURRENT_FILE")" 2>/dev/null
      if [[ -n "$p" && "$p" != "$last_path" ]]; then
        last_path="$p"
        [[ "$(quote_mode)" == 0 ]] && quote_now
      fi
      fast=$(( fast + FAST ))
      (( fast < TICK )) && continue
      fast=0
      hyprctl version >/dev/null 2>&1 || exit 0   # this Hyprland session is gone
      if enabled; then
        elapsed=$(( elapsed + TICK ))
        if (( elapsed >= $(interval) )); then change; elapsed=0; fi
      else
        elapsed=0
      fi
      case "$(quote_mode)" in
        1) (( $(date +%s) - last_quote >= 3600 )) && quote_now ;;
        2) [[ "$(date +%F)" != "$last_quote_day" ]] && quote_now ;;
      esac
    done
    ;;
  "") change ;;
  *) sed -n '2,15p' "$0"; exit 2 ;;
esac
