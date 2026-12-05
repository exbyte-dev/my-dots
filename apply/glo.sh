#!/usr/bin/env bash
# Install the Glo router pill (data balance + network mode) into ii's bar. Idempotent: safe
# to run again, e.g. after "./setup install" overwrote ~/.config/quickshell.
# Shown only when Settings > Extras > Bar > Glo router is on (OverlaySettings) and the router answers.
#   apply/glo.sh          install / update
#   apply/glo.sh --remove take it out (the bar loads the pill by file name, so it keeps working)
# Needs OverlaySettings (apply/settings.sh) and the glorouter CLI (pipx); talks to the router
# through glo/glo-router.sh, which stays here in the overlay.
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
II="${II_DIR:-$HOME/.config/quickshell/ii}"
SERVICE="$II/services/GloRouter.qml"
PILL="$II/modules/ii/bar/GloRouterPill.qml"

if [[ "${1:-}" == "--remove" ]]; then
  rm -f "$PILL" "$SERVICE"   # the pill first: it is the only thing that uses the service
  echo "Glo router pill removed"
  exit 0
fi

[[ -d "$II/services" && -d "$II/modules/ii/bar" ]] || { echo "!! $II/services or modules/ii/bar missing (ii layout changed?)"; exit 1; }
[[ -f "$II/modules/common/OverlaySettings.qml" ]] || { echo "!! OverlaySettings.qml missing: run apply/settings.sh first"; exit 1; }
chmod +x "$O/glo/glo-router.sh" "$O/glo/glo-router.py" "$O/glo/glo-phone.py"
install -Dm644 "$O/quickshell/GloRouter.qml" "$SERVICE"    # the service first, so the pill never names a missing type
install -Dm644 "$O/quickshell/GloRouterPill.qml" "$PILL"
command -v glorouter >/dev/null 2>&1 || [[ -e "$HOME/.local/bin/glorouter" ]] \
  || echo "note: glorouter isn't installed (pipx install glorouter); the pill stays hidden until it is"
# The balance comes off the phone (KDE Connect texts INFO to 312 from its Glo SIM): see glo/glo-phone.py
command -v kdeconnectd >/dev/null 2>&1 && /usr/bin/python3 -c "import dbus, gi" 2>/dev/null \
  || echo "note: kdeconnect, python-dbus or python-gobject missing; the balance falls back to USSD on the router"
echo "Glo router pill installed"
