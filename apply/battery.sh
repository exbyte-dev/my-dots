#!/usr/bin/env bash
# Battery extras for ii: the Battery care quick toggle (stop charging at 80%) and mouse/keyboard/
# headset batteries in the bar's battery popup. Idempotent.
#   apply/battery.sh          install / update
#   apply/battery.sh --remove take them out
# Battery care also needs apply/battery-care.sh once (udev rule, asks for sudo; ii updates keep it).
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
II="${II_DIR:-$HOME/.config/quickshell/ii}"
BAR="$II/modules/ii/bar"
POPUP="$BAR/BatteryPopup.qml"
MODELS="$II/modules/common/models/quickToggles"
ANDROID="$II/modules/ii/sidebarRight/quickToggles/androidStyle"

patch_popup() { # patch_popup add|remove
  python3 -I - "$POPUP" "$1" <<'PY'
import sys
path, mode = sys.argv[1:3]
text = open(path).read()
LINE = "\n        PeripheralBatteries {} // [rice-recovery] mouse/keyboard batteries (apply/battery.sh)\n"
orig = text
text = text.replace(LINE, "")
if mode == "add":
    anchor = "            value: `${(Battery.health).toFixed(1)}%`\n        }\n"
    if text.count(anchor) != 1:
        sys.exit("!! BatteryPopup.qml: the Health row wasn't found once. Not patching.")
    text = text.replace(anchor, anchor + LINE)
if text != orig:
    open(path, "w").write(text)
    print("BatteryPopup.qml: peripheral batteries " + ("added" if mode == "add" else "removed"))
PY
}

if [[ "${1:-}" == "--remove" ]]; then
  patch_popup remove
  python3 -I "$O/lib/quick-toggle.py" remove batteryCare "$II"
  rm -f "$BAR/PeripheralBatteries.qml" "$II/services/BatteryCare.qml" "$MODELS/BatteryCareToggle.qml" "$ANDROID/AndroidBatteryCareToggle.qml"
  echo "battery extras removed"
  exit 0
fi

[[ -f "$POPUP" ]] || { echo "!! $POPUP not found (ii layout changed?)"; exit 1; }
chmod +x "$O/battery/battery-care.sh"
install -Dm644 "$O/quickshell/BatteryCare.qml" "$II/services/BatteryCare.qml"
install -Dm644 "$O/quickshell/BatteryCareToggle.qml" "$MODELS/BatteryCareToggle.qml"
install -Dm644 "$O/quickshell/AndroidBatteryCareToggle.qml" "$ANDROID/AndroidBatteryCareToggle.qml"
install -Dm644 "$O/quickshell/PeripheralBatteries.qml" "$BAR/PeripheralBatteries.qml"
python3 -I "$O/lib/quick-toggle.py" add batteryCare AndroidBatteryCareToggle "$II" || exit 1
patch_popup add || exit 1
"$O/apply/battery-care.sh" --check || echo "note: Battery care needs a one-time setup: $O/apply/battery-care.sh (asks for sudo)"
echo "battery extras installed"
