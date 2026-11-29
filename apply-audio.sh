#!/usr/bin/env bash
# Speaker and mic sliders in ii's sidebar: an arrow beside each unfolds the devices to switch
# between and a volume slider per app (OverlayAudioSlider.qml). Idempotent.
#   apply-audio.sh          install / update
#   apply-audio.sh --remove take it out
# Patches QuickSliders.qml, which "./setup install" overwrites, so post-update.sh re-runs this.
# The sliders show only with Settings > Sidebar > Quick sliders on (volume and/or mic).
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
II="${II_DIR:-$HOME/.config/quickshell/ii}"
SIDEBAR="$II/modules/ii/sidebarRight"
SLIDERS="$SIDEBAR/QuickSliders.qml"

patch_sliders() { # patch_sliders add|remove: wrap the volume and mic QuickSliders in OverlayAudioSlider
  python3 -I - "$SLIDERS" "$1" <<'PY'
import sys
path, mode = sys.argv[1:3]
OPEN = "            sourceComponent: OverlayAudioSlider { // [rice-recovery] devices + app volumes (apply-audio.sh)"
PLAIN = "            sourceComponent: QuickSlider {"
CLOSE = "            }"
KINDS = {'materialSymbol: "volume_up"': "true", 'materialSymbol: "mic"': "false"}
text = open(path).read()
lines = text.split("\n")

def unwrap(lines):
    out, i = [], 0
    while i < len(lines):
        if lines[i] == OPEN:
            j = lines.index(CLOSE, i)
            inner = lines[i + 3:j - 1]  # skip OPEN, isSink, "QuickSlider {" ... and the inner "}"
            out += [PLAIN] + [l[4:] if l.startswith("    ") else l for l in inner] + [CLOSE]
            i = j + 1
        else:
            out.append(lines[i]); i += 1
    return out

lines = unwrap(lines)
if mode == "add":
    starts = [i for i, l in enumerate(lines) if l == PLAIN and i + 1 < len(lines) and lines[i + 1].strip() in KINDS]
    found = sorted(lines[i + 1].strip() for i in starts)
    if found != sorted(KINDS):
        sys.exit("!! QuickSliders.qml changed upstream (volume/mic sliders not found once each). Not patching.")
    for i in reversed(starts):
        j = lines.index(CLOSE, i)
        sink = KINDS[lines[i + 1].strip()]
        body = ["    " + l if l else l for l in lines[i + 1:j]]
        lines[i:j + 1] = [OPEN, "                isSink: " + sink, "                QuickSlider {"] + body + ["                }", CLOSE]
new = "\n".join(lines)
if new != text:
    open(path, "w").write(new)
    print("QuickSliders.qml: device + app volume panels " + ("added" if mode == "add" else "removed"))
PY
}

if [[ "${1:-}" == "--remove" ]]; then
  patch_sliders remove   # the patch first, so nothing names a missing file
  rm -f "$SIDEBAR/OverlayAudioSlider.qml"
  echo "audio slider extras removed"
  exit 0
fi

[[ -f "$SLIDERS" ]] || { echo "!! $SLIDERS not found (ii layout changed?)"; exit 1; }
install -Dm644 "$O/quickshell/OverlayAudioSlider.qml" "$SIDEBAR/OverlayAudioSlider.qml"
patch_sliders add || exit 1
echo "audio slider extras installed"
