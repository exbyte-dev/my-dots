#!/usr/bin/env bash
# App drawer for ii: search, category chips, "Frequently used" and a grid of every app,
# opened with Super+Space (hypr/custom/keybinds.lua). Idempotent.
#   apply-app-drawer.sh          install / update
#   apply-app-drawer.sh --remove take it out
# Installs quickshell/overlayAppDrawer/ as ii's modules/ii/overlayAppDrawer and patches
# IllogicalImpulseFamily.qml (one import + one PanelLoader). Quickshell hot-reloads it.
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
II="${II_DIR:-$HOME/.config/quickshell/ii}"
FAMILY="$II/panelFamilies/IllogicalImpulseFamily.qml"
DEST="$II/modules/ii/overlayAppDrawer"

patch_family() { # patch_family add|remove
  python3 -I - "$FAMILY" "$1" <<'PY'
import sys
path, mode = sys.argv[1:3]
text = open(path).read()
IMPORT = "import qs.modules.ii.overlayAppDrawer // [rice-recovery] app drawer (apply-app-drawer.sh)\n"
LOADER = "    PanelLoader { component: OverlayAppDrawer {} } // [rice-recovery] app drawer (apply-app-drawer.sh)\n"
orig = text
text = text.replace(IMPORT, "").replace(LOADER, "")
if mode == "add":
    imp_anchor = "import qs.modules.ii.wallpaperSelector\n"
    anchor = "    PanelLoader { component: WallpaperSelector {} }\n"
    if text.count(imp_anchor) != 1 or text.count(anchor) != 1:
        sys.exit("!! IllogicalImpulseFamily.qml: expected the wallpaperSelector import and loader once. Not patching.")
    text = text.replace(imp_anchor, imp_anchor + IMPORT).replace(anchor, anchor + LOADER)
if text != orig:
    open(path, "w").write(text)
    print("IllogicalImpulseFamily.qml: app drawer " + ("added" if mode == "add" else "removed"))
PY
}

if [[ "${1:-}" == "--remove" ]]; then
  patch_family remove || exit 1   # the loader first, so it never names a missing module
  rm -rf "$DEST"
  echo "app drawer removed"
  exit 0
fi

[[ -f "$FAMILY" ]] || { echo "!! $FAMILY not found (ii layout changed?)"; exit 1; }
mkdir -p "$DEST"
for f in "$O"/quickshell/overlayAppDrawer/*.qml; do install -m644 "$f" "$DEST/"; done
# drop files that no longer exist in the overlay
for f in "$DEST"/*.qml; do [[ -f "$O/quickshell/overlayAppDrawer/$(basename "$f")" ]] || rm -f "$f"; done
patch_family add || exit 1
echo "app drawer installed"
