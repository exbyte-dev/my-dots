#!/usr/bin/env bash
# Keep the bottom audio visualizer running in this Hyprland session.
#   run.sh --loop     supervise it (started from ~/.config/hypr/custom/execs.lua)
#   run.sh --toggle   hide / show it (Super+Alt+V)
# ii's "restart widgets" (Ctrl+Super+R) runs "killall qs", which also kills the
# visualizer; the loop brings it back within 2 s unless it was toggled off.
set -uo pipefail
D="$HOME/.local/share/ii-overlay/visualizer"
RUN="${XDG_RUNTIME_DIR:-/tmp}"
OFF="$RUN/ii-visualizer.off"
PATTERN="^qs -p $D/shell.qml"

case "${1:-}" in
  --toggle)
    if [[ -e "$OFF" ]]; then rm -f "$OFF"; echo "visualizer on"
    else touch "$OFF"; pkill -f -- "$PATTERN"; echo "visualizer off"; fi
    ;;
  --loop)
    [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || { echo "not inside Hyprland, doing nothing"; exit 0; }
    exec 9>"$RUN/ii-visualizer.lock"
    flock -n 9 || { echo "already running"; exit 0; }
    while hyprctl version >/dev/null 2>&1; do
      if [[ -e "$OFF" ]]; then sleep 2; continue; fi
      qs -p "$D/shell.qml" >/dev/null 2>&1 9>&-
      sleep 2
    done
    ;;
  *) sed -n '2,6p' "$0"; exit 2 ;;
esac
