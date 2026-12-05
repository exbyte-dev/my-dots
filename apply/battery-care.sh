#!/usr/bin/env bash
# One-time setup for the Battery care toggle: installs a udev rule that lets group wheel change
# BAT0's charge mode and thresholds, then applies it to the running system. Asks for sudo.
# Idempotent; survives ii updates (it only touches /etc/udev/rules.d).
#   apply/battery-care.sh          install
#   apply/battery-care.sh --check  exit 0 if already in place
#   apply/battery-care.sh --remove remove the rule (charging goes back to whatever the firmware keeps)
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
SRC="$O/battery/90-ii-battery-care.rules"
DEST="/etc/udev/rules.d/90-ii-battery-care.rules"
B="/sys/class/power_supply/BAT0"

case "${1:-}" in
  --check)
    # comments may differ from the installed copy (e.g. a path in them), the rules may not
    cmp -s <(grep -v '^#' "$SRC") <(grep -v '^#' "$DEST") && [[ -w "$B/charge_types" ]] && exit 0
    exit 1 ;;
  --remove)
    sudo rm -f "$DEST" && sudo udevadm control --reload && echo "rule removed (reboot to drop the write access)"
    exit $? ;;
esac

[[ -f "$B/charge_types" ]] || { echo "!! $B/charge_types not found: this laptop doesn't expose charge modes"; exit 1; }
id -nG | grep -qw wheel || { echo "!! $(id -un) isn't in group wheel"; exit 1; }
sudo install -Dm644 "$SRC" "$DEST" || exit 1
sudo udevadm control --reload || exit 1
sudo udevadm trigger --action=add --subsystem-match=power_supply --sysname-match=BAT0 || exit 1
sudo udevadm settle --timeout=5
if [[ -w "$B/charge_types" ]]; then echo "Battery care: ready (toggle it in quick settings)"
else echo "!! rule installed but $B/charge_types still isn't writable; log out and in (group wheel) or reboot"; exit 1; fi
