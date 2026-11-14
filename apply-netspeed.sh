#!/usr/bin/env bash
# Install the network meter into ii's bar. Idempotent: safe to run again,
# e.g. after "./setup install" overwrote ~/.config/quickshell.
# Shown only when Settings > Extras > Bar > Network meter is on (OverlaySettings).
#   apply-netspeed.sh          install / reinstall (also upgrades an older insertion)
#   apply-netspeed.sh --remove take it out again
set -uo pipefail
SRC="$HOME/.local/share/ii-overlay/quickshell/NetworkSpeed.qml"
BAR="${II_BAR_DIR:-$HOME/.config/quickshell/ii/modules/ii/bar}"
CONTENT="$BAR/BarContent.qml"
MARK="// [rice-recovery] network meter"
WANT="            $MARK v2
            NetworkSpeed {
                visible: root.useShortenedForm < 2 && OverlaySettings.options.networkMeter.enable
            }
"

[[ -f "$CONTENT" ]] || { echo "!! $CONTENT not found (ii layout changed?)"; exit 1; }

python3 -I - "$CONTENT" "$MARK" "$WANT" "${1:-}" <<'PY'
import sys, re
path, mark, want, mode = sys.argv[1:5]
text = open(path).read()
# Drop any earlier insertion: marker line, the NetworkSpeed block, and one blank line.
old = re.compile(r"            " + re.escape(mark) + r"[^\n]*\n            NetworkSpeed \{\n(?:.*\n)*?            \}\n\n?")
text, removed = old.subn("", text)
if mode == "--remove":
    open(path, "w").write(text); print(f"removed ({removed} block)"); sys.exit(0)
anchor = "            Media {\n"
n = text.count(anchor)
if n != 1:
    sys.exit(f"!! expected exactly one 'Media {{' anchor in BarContent.qml, found {n}. Not patching.")
new = text.replace(anchor, want + "\n" + anchor)
if new == open(path).read():
    print("already in BarContent.qml"); sys.exit(0)
open(path, "w").write(new)
print("BarContent.qml: network meter " + ("updated" if removed else "inserted"))
PY
rc=$?
if [[ "${1:-}" == "--remove" ]]; then rm -f "$BAR/NetworkSpeed.qml"; exit $rc; fi
(( rc == 0 )) && cp -f "$SRC" "$BAR/NetworkSpeed.qml"
exit $rc
