#!/usr/bin/env bash
# Snapshot the personal ii config into this repo and commit it (local only).
#   save.sh ["commit message"]
# Saves ~/.config/hypr/custom/, hypridle.conf (personal idle steps), ii's config.json
# and overlay.json (Settings > Extras) into saved/. Run it after changing settings
# you'd like to keep.
set -euo pipefail
O="$HOME/.local/share/ii-overlay"
mkdir -p "$O/saved/hypr-custom" "$O/saved/hypr" "$O/saved/illogical-impulse"
rsync -a --delete "$HOME/.config/hypr/custom/" "$O/saved/hypr-custom/"
cp -f "$HOME/.config/hypr/hypridle.conf" "$O/saved/hypr/hypridle.conf"
# The clock quote is runtime state (quote.sh rewrites it on every wallpaper change); keep it out
jq '.background.widgets.clock.quote.text = ""' "$HOME/.config/illogical-impulse/config.json" > "$O/saved/illogical-impulse/config.json"
[[ -f "$HOME/.config/illogical-impulse/overlay.json" ]] && cp -f "$HOME/.config/illogical-impulse/overlay.json" "$O/saved/illogical-impulse/overlay.json"
cd "$O"
git add -A
if git diff --cached --quiet; then
  echo "nothing new to save"
  exit 0
fi
git commit -q -m "${1:-Save hypr custom config and ii config.json}"
git log -1 --oneline
