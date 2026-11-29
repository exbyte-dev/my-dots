#!/usr/bin/env bash
# Desktop cards (now playing + lyrics + heard today, GitHub dev card) for ii. Idempotent.
#   apply-desktop.sh          install / update
#   apply-desktop.sh --remove take them out
# Installs quickshell/overlayDesktop/ as ii's modules/ii/overlayDesktop and DevStats.qml as a
# service, and patches ii's Background.qml (one import + one Loader) so the cards draw inside the
# wallpaper window (a separate "bottom" layer window ends up under ii's wallpaper). The import is
# also what makes Quickshell register the folder as a module, so the cards can see each other.
# Needs OverlaySettings (apply-settings.sh) and NearbyMusic/Lyrics (apply-music.sh).
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
II="${II_DIR:-$HOME/.config/quickshell/ii}"
FAMILY="$II/panelFamilies/IllogicalImpulseFamily.qml"
BACKGROUND="$II/modules/ii/background/Background.qml"
DEST="$II/modules/ii/overlayDesktop"

patch_family() { # patch_family remove: the first version added its own window there; take it out
  python3 -I - "$FAMILY" "$1" <<'PY'
import sys
path, mode = sys.argv[1:3]
text = open(path).read()
IMPORT = "import qs.modules.ii.overlayDesktop // [rice-recovery] desktop cards\n"
LOADER = "    PanelLoader { component: OverlayDesktop {} } // [rice-recovery] desktop cards\n"
new = text.replace(IMPORT, "").replace(LOADER, "")
if new != text:
    open(path, "w").write(new)
    print("IllogicalImpulseFamily.qml: old desktop-cards window removed")
PY
}

patch_background() { # patch_background add|remove: create the cards inside ii's wallpaper window
  python3 -I - "$BACKGROUND" "$1" <<'PY'
import re, sys
path, mode = sys.argv[1:3]
text = open(path).read()
IMPORT = "import qs.modules.ii.overlayDesktop // [rice-recovery] desktop cards (apply-desktop.sh)\n"
BLOCK = ("            Loader { // [rice-recovery] desktop cards (apply-desktop.sh)\n"
         "                anchors.fill: parent\n"
         "                z: 1 // above ii's clock/weather\n"
         "                active: !GlobalStates.screenLocked\n"
         "                sourceComponent: OverlayDesktopCards {}\n"
         "            }\n\n")
orig = text
text = text.replace(IMPORT, "").replace(BLOCK, "")
# the earlier version loaded the cards by path; drop that block too
text = re.sub(r"            Loader \{ // \[rice-recovery\] desktop cards \(apply-desktop.sh\)\n(?:.*\n)*?            \}\n\n", "", text)
if mode == "add":
    imp_anchor = "import qs.modules.ii.background.widgets\n"
    anchor = "            WidgetCanvas {\n                id: widgetCanvas\n"
    if text.count(anchor) != 1 or text.count(imp_anchor) != 1:
        sys.exit("!! Background.qml: expected the widgets import and WidgetCanvas once. Not patching.")
    text = text.replace(imp_anchor, IMPORT + imp_anchor).replace(anchor, BLOCK + anchor)
if text != orig:
    open(path, "w").write(text)
    print("Background.qml: desktop cards " + ("added" if mode == "add" else "removed"))
PY
}

if [[ "${1:-}" == "--remove" ]]; then
  patch_background remove || exit 1   # the loader first, so it never names a missing file
  patch_family remove
  rm -rf "$DEST"
  rm -f "$II/services/DevStats.qml"
  echo "desktop cards removed"
  exit 0
fi

[[ -f "$BACKGROUND" ]] || { echo "!! $BACKGROUND not found (ii layout changed?)"; exit 1; }
[[ -f "$II/services/NearbyMusic.qml" && -f "$II/services/Lyrics.qml" ]] || { echo "!! run apply-music.sh first"; exit 1; }
chmod +x "$O/dev/dev-stats.py"
install -Dm644 "$O/quickshell/DevStats.qml" "$II/services/DevStats.qml"
mkdir -p "$DEST"
for f in "$O"/quickshell/overlayDesktop/*.qml; do install -m644 "$f" "$DEST/"; done
# drop files that no longer exist in the overlay
for f in "$DEST"/*.qml; do [[ -f "$O/quickshell/overlayDesktop/$(basename "$f")" ]] || rm -f "$f"; done
patch_family remove   # the first version used its own window; ii's wallpaper covered it
patch_background add || exit 1
echo "desktop cards installed"
