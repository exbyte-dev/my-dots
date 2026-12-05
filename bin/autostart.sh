#!/usr/bin/env bash
# Launch the startup apps listed in Settings > Extras > Startup apps
# (~/.config/illogical-impulse/overlay.json, key autostart.apps).
# Called once at login from ~/.config/hypr/custom/execs.lua.
#   autostart.sh            launch every enabled app
#   autostart.sh --dry-run  print what would be launched
# Apps go through Hyprland's exec so a workspace can be attached to that one launch;
# windows the app opens later (dialogs, compose windows) are not affected.
set -uo pipefail
CFG="$HOME/.config/illogical-impulse/overlay.json"
DRY=false; [[ "${1:-}" == "--dry-run" ]] && DRY=true

# No list yet (Settings never opened since this was added): fall back to the defaults.
if ! jq -e '.autostart.apps' "$CFG" >/dev/null 2>&1; then
  apps='[{"name":"Thunderbird","command":"thunderbird","workspace":3,"enable":true}]'
else
  apps="$(jq -c '.autostart.apps' "$CFG")"
fi

jq -r '.[] | select(.enable == true and (.command // "") != "") | "\(.workspace // 0)\t\(.command)"' <<<"$apps" |
while IFS=$'\t' read -r ws cmd; do
  if [[ "$cmd" == *']==]'* ]]; then echo "skip (unsupported characters): $cmd" >&2; continue; fi
  if [[ "$ws" =~ ^[1-9][0-9]*$ ]]; then
    lua="hl.exec_cmd([==[$cmd]==], { workspace = \"$ws silent\" })"
  else
    lua="hl.exec_cmd([==[$cmd]==])"
  fi
  if $DRY; then echo "$lua"; else hyprctl eval "$lua" >/dev/null; fi
done
