#!/usr/bin/env bash
# Boot splash: the "cuts" Plymouth animation (AUR plymouth-theme-cuts-git), recoloured from
# its mint green to an accent colour, installed as a separate theme "cuts-accent".
#   sudo plymouth-accent.sh            colour = the wallpaper palette's primary right now
#   sudo plymouth-accent.sh '#c4c0ff'  a colour of your choice
#   sudo plymouth-accent.sh --remove   back to the stock "cuts" theme
# The package's own files are not changed. Rebuilds the initramfs with EndeavourOS's
# dracut-rebuild (about a minute), because Plymouth runs from it.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "run it with sudo: sudo $0 ${*:-}"; exit 1; }
SRC=/usr/share/plymouth/themes/cuts
DST=/usr/share/plymouth/themes/cuts-accent
[[ -d "$SRC" ]] || { echo "!! $SRC missing (is plymouth-theme-cuts-git installed?)"; exit 1; }

if [[ "${1:-}" == "--remove" ]]; then
  plymouth-set-default-theme cuts
  rm -rf "$DST"
  dracut-rebuild
  echo "boot splash: stock cuts again"
  exit 0
fi

COLOUR="${1:-}"
if [[ -z "$COLOUR" ]]; then
  U="${SUDO_USER:-$(logname)}"
  COLOUR="$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["primary"])' \
    "$(getent passwd "$U" | cut -d: -f6)/.local/state/quickshell/user/generated/colors.json")"
fi
[[ "$COLOUR" =~ ^#[0-9a-fA-F]{6}$ ]] || { echo "!! not a #rrggbb colour: $COLOUR"; exit 1; }

rm -rf "$DST"; mkdir -p "$DST"
# The frames are green on opaque black, so the green channel is the shape's intensity
# (anti-aliased edges included): map it from black to the accent colour.
for f in "$SRC"/progress-*.png; do
  magick "$f" -channel G -separate +channel +level-colors "black,$COLOUR" "PNG24:$DST/$(basename "$f")"
done
cp "$SRC/cuts.script" "$DST/cuts-accent.script"
cp "$SRC/LICENSE" "$DST/"
cat > "$DST/cuts-accent.plymouth" <<EOF
[Plymouth Theme]
Name=cuts-accent
Description=cuts by adi1090x, recoloured to $COLOUR (ii-overlay plymouth-accent.sh)
ModuleName=script

[script]
ImageDir=$DST
ScriptFile=$DST/cuts-accent.script
EOF

plymouth-set-default-theme cuts-accent
dracut-rebuild
echo "boot splash: cuts-accent ($COLOUR). You'll see it at the next boot."
