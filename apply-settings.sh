#!/usr/bin/env bash
# Add the "Extras" page to ii's settings app, plus the OverlaySettings singleton
# that the extras read. Idempotent; safe to run again after ii updates.
#   apply-settings.sh           install / reinstall
#   apply-settings.sh --remove  restore ii's settings.qml from ~/.cache/dots-hyprland, remove our files
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
II="${II_DIR:-$HOME/.config/quickshell/ii}"
REPO_II="$HOME/.cache/dots-hyprland/dots/.config/quickshell/ii"

if [[ "${1:-}" == "--remove" ]]; then
  cp -f "$REPO_II/settings.qml" "$II/settings.qml"
  rm -f "$II/modules/settings/ExtrasConfig.qml" "$II/modules/common/OverlaySettings.qml"
  echo "removed (overlay.json is kept)"; exit 0
fi

[[ -f "$II/settings.qml" ]] || { echo "!! $II/settings.qml not found"; exit 1; }
install -Dm644 "$O/quickshell/OverlaySettings.qml" "$II/modules/common/OverlaySettings.qml"
install -Dm644 "$O/quickshell/ExtrasConfig.qml" "$II/modules/settings/ExtrasConfig.qml"

python3 -I - "$II/settings.qml" <<'PY'
import sys
path = sys.argv[1]
text = open(path).read()
MARK = "// [rice-recovery] extras"
if MARK in text:
    print("settings.qml: Extras page already listed"); sys.exit(0)
anchor = '        {\n            name: Translation.tr("About"),\n'
n = text.count(anchor)
if n != 1:
    sys.exit(f"!! settings.qml: expected the About page entry once, found {n}. Not patching.")
entry = ('        { ' + MARK + '\n'
         '            name: Translation.tr("Extras"),\n'
         '            icon: "auto_awesome",\n'
         '            component: "modules/settings/ExtrasConfig.qml"\n'
         '        },\n')
with open(path, "w") as f:
    f.write(text.replace(anchor, entry + anchor))
print("settings.qml: Extras page added")
PY
