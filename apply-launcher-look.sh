#!/usr/bin/env bash
# Launcher look: a roomier, rounder fuzzel with icons, a search glyph and a match counter,
# colored from the wallpaper like the rest of ii. Idempotent: safe to run again, e.g. after
# "./setup install" put ii's fuzzel.ini and matugen fuzzel template back.
#   apply-launcher-look.sh          install / update, and recolor fuzzel from the current scheme
#   apply-launcher-look.sh --remove ii's fuzzel.ini and matugen template back
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
INI="$HOME/.config/fuzzel/fuzzel.ini"
TPL="$HOME/.config/matugen/templates/fuzzel/fuzzel_theme.ini"
THEME="$HOME/.config/fuzzel/fuzzel_theme.ini"
COLORS="$HOME/.local/state/quickshell/user/generated/colors.json"
II="$HOME/.cache/dots-hyprland/dots/.config"

# Fill the matugen template from the scheme ii generated for the current wallpaper, so the
# new colors show now instead of at the next wallpaper change.
render() {
  [[ -f "$COLORS" ]] || { echo "!! $COLORS missing; fuzzel gets its colors at the next wallpaper change"; return 0; }
  python3 - "$TPL" "$COLORS" "$THEME" <<'PY'
import json, re, sys
tpl, colors, out = sys.argv[1:]
c = json.load(open(colors))
text = re.sub(r"\{\{colors\.(\w+)\.default\.hex_stripped\}\}",
              lambda m: c[m.group(1)].lstrip("#"), open(tpl).read())
open(out, "w").write(text)
PY
}

if [[ "${1:-}" == "--remove" ]]; then
  cp -f "$II/fuzzel/fuzzel.ini" "$INI" && echo "fuzzel.ini: ii's version restored"
  cp -f "$II/matugen/templates/fuzzel/fuzzel_theme.ini" "$TPL" && echo "matugen fuzzel template: ii's version restored"
  render && echo "fuzzel_theme.ini: recolored with ii's template"
  exit 0
fi

mkdir -p "$(dirname "$INI")" "$(dirname "$TPL")"
cp -f "$O/launcher/fuzzel.ini" "$INI" && echo "fuzzel.ini installed"
cp -f "$O/launcher/fuzzel_theme.ini" "$TPL" && echo "matugen fuzzel template installed"
render && echo "fuzzel_theme.ini: colored from the current wallpaper"
fuzzel --check-config >/dev/null 2>&1 || { echo "!! fuzzel --check-config failed"; fuzzel --check-config; exit 1; }
echo "fuzzel config ok"
