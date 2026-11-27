#!/usr/bin/env bash
# Login screen background: the current wallpaper, zoomed and blurred like ii's lock screen
# (lock.blur: radius 100, extraZoom 1.1), slightly darkened so the login text stays readable.
#   login-background.sh            write ~/Pictures/login-background.jpg, then open
#                                  System Settings > Login Screen to pick it
#   login-background.sh --no-open  only write the image
# Plasma Login keeps its wallpaper in a root-only folder, so the image has to go in through
# that settings page (it asks for your password). Run this again for a newer wallpaper.
set -euo pipefail
OUT="$HOME/Pictures/login-background.jpg"
WALL="$(python3 -I -c 'import json, os; print(json.load(open(os.path.expanduser("~/.config/illogical-impulse/config.json")))["background"]["wallpaperPath"])')"
case "${WALL,,}" in
  *.mp4|*.webm|*.mkv|*.avi|*.mov)
    WALL="$(python3 -I -c 'import json, os; print(json.load(open(os.path.expanduser("~/.config/illogical-impulse/config.json")))["background"]["thumbnailPath"])')" ;;
esac
[[ -f "$WALL" ]] || { echo "!! wallpaper not found: $WALL"; exit 1; }

read -r W H < <(hyprctl monitors -j 2>/dev/null | python3 -I -c 'import json, sys; m = json.load(sys.stdin)[0]; print(m["width"], m["height"])' || echo "1920 1080")
ZW=$(( W * 11 / 10 )); ZH=$(( H * 11 / 10 ))
# Blur at quarter size (same look as a large-radius blur, much faster), then scale back up.
magick "$WALL" -resize "${ZW}x${ZH}^" -gravity center -extent "${W}x${H}" \
  -resize 25% -blur 0x10 -resize "${W}x${H}!" -brightness-contrast -12x0 -quality 92 "$OUT"
echo "wrote $OUT (from $(basename "$WALL"))"

if [[ "${1:-}" != "--no-open" ]]; then
  echo "opening System Settings > Login Screen: set its wallpaper to $OUT"
  setsid -f systemsettings kcm_plasmalogin >/dev/null 2>&1
fi
