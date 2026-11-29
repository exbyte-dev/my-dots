#!/usr/bin/env bash
# [rice-recovery] Battery care for the Dell Latitude: stop charging early while plugged in.
#   battery-care.sh status          JSON: {"on", "type", "start", "end", "writable"}
#   battery-care.sh on START END    Custom charging between START and END %
#   battery-care.sh off             back to Dell's Adaptive charging
# Writing needs the udev rule from apply-battery-care.sh (makes these files writable by group wheel).
# Source of truth: ~/.local/share/ii-overlay/battery/battery-care.sh
set -u
B="${BATTERY_SYSFS:-/sys/class/power_supply/BAT0}"
TYPES="$B/charge_types"
current_type() { sed -n 's/.*\[\([^]]*\)\].*/\1/p' "$TYPES" 2>/dev/null; }
writable() { [[ -w "$TYPES" && -w "$B/charge_control_start_threshold" && -w "$B/charge_control_end_threshold" ]]; }
json() {
  local t; t="$(current_type)"
  printf '{"on": %s, "type": "%s", "start": %s, "end": %s, "writable": %s, "supported": %s}\n' \
    "$([[ "$t" == Custom ]] && echo true || echo false)" "$t" \
    "$(cat "$B/charge_control_start_threshold" 2>/dev/null || echo 0)" \
    "$(cat "$B/charge_control_end_threshold" 2>/dev/null || echo 0)" \
    "$(writable && echo true || echo false)" \
    "$([[ -f "$TYPES" ]] && echo true || echo false)"
}
case "${1:-status}" in
  status) json ;;
  on)
    start="${2:-75}"; end="${3:-80}"
    (( start >= 50 && end <= 100 && end >= start + 5 )) || { echo "start must be >= 50 and end >= start + 5" >&2; exit 2; }
    writable || { echo "not writable: run ~/.local/share/ii-overlay/apply-battery-care.sh once" >&2; exit 3; }
    # Dell needs the thresholds in an order that keeps start < end at every step
    if (( end > $(cat "$B/charge_control_start_threshold") )); then
      echo "$end" > "$B/charge_control_end_threshold" && echo "$start" > "$B/charge_control_start_threshold"
    else
      echo "$start" > "$B/charge_control_start_threshold" && echo "$end" > "$B/charge_control_end_threshold"
    fi || exit 4
    echo Custom > "$TYPES" || exit 4
    json ;;
  off)
    writable || { echo "not writable: run ~/.local/share/ii-overlay/apply-battery-care.sh once" >&2; exit 3; }
    echo Adaptive > "$TYPES" || exit 4
    json ;;
  *) echo "usage: battery-care.sh status | on START END | off" >&2; exit 1 ;;
esac
