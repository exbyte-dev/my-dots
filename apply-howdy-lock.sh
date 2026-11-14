#!/usr/bin/env bash
# Add Howdy face unlock to ii's Quickshell lock screen. Idempotent: safe to
# run again, e.g. after "./setup install" overwrote ~/.config/quickshell.
#   apply-howdy-lock.sh           install / reinstall
#   apply-howdy-lock.sh --remove  restore ii's original lock files (from ~/.cache/dots-hyprland)
#
# Same pattern as ii's own fingerprint unlock: a second PamContext with a
# private PAM file (pam/howdy.conf: "auth sufficient pam_howdy.so"), run as the
# user. No system PAM file is touched. One scan (Howdy timeout 4 s) when the
# screen locks, and one each time Enter is pressed with an empty password field.
# Typing the password works exactly as before.
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
LOCK="${II_LOCK_DIR:-$HOME/.config/quickshell/ii/modules/common/panels/lock}"
REPO_LOCK="$HOME/.cache/dots-hyprland/dots/.config/quickshell/ii/modules/common/panels/lock"

if [[ "${1:-}" == "--remove" ]]; then
  for f in LockContext.qml LockScreen.qml; do cp -f "$REPO_LOCK/$f" "$LOCK/$f"; done
  rm -f "$LOCK/pam/howdy.conf"
  echo "removed: lock files restored from $REPO_LOCK"; exit 0
fi

[[ -f "$LOCK/LockContext.qml" && -f "$LOCK/LockScreen.qml" ]] || { echo "!! ii lock files not found in $LOCK"; exit 1; }
install -Dm644 "$O/quickshell/howdy.conf" "$LOCK/pam/howdy.conf"

python3 -I - "$LOCK" <<'PY'
import sys, pathlib
lock = pathlib.Path(sys.argv[1])
MARK = "[rice-recovery] howdy"

def patch(path, edits):
    p = lock / path
    text = p.read_text()
    if MARK in text:
        print(f"already patched: {path}")
        return
    for anchor, insert, where in edits:
        n = text.count(anchor)
        if n != 1:
            sys.exit(f"!! {path}: expected anchor once, found {n}: {anchor!r}. Not patching.")
        text = text.replace(anchor, anchor + insert if where == "after" else insert + anchor)
    with open(p, "w") as f:   # write in place (same inode) so Quickshell notices
        f.write(text)
    print(f"patched: {path}")

patch("LockContext.qml", [
    ("    function tryUnlock(alsoInhibitIdle = false) {\n",
     "        // [rice-recovery] howdy: Enter with an empty password field = face unlock\n"
     "        if (root.currentText.length === 0) { root.tryFaceUnlock(); return; }\n",
     "after"),
    ("    function stopFingerPam() {\n",
     "        // [rice-recovery] howdy: also stop a running face scan\n"
     "        if (facePam.active) facePam.abort();\n",
     "after"),
    ("    PamContext {\n        id: fingerPam\n",
     "    // [rice-recovery] howdy face unlock, same pattern as fingerPam below:\n"
     "    // private PAM file pam/howdy.conf, run as the user. One scan (Howdy\n"
     "    // timeout 4 s) on lock and on Enter with an empty field.\n"
     "    function tryFaceUnlock() {\n"
     "        if (!facePam.active) facePam.start();\n"
     "    }\n"
     "\n"
     "    PamContext {\n"
     "        id: facePam\n"
     "\n"
     "        configDirectory: \"pam\"\n"
     "        config: \"howdy.conf\"\n"
     "\n"
     "        onCompleted: result => {\n"
     "            if (result == PamResult.Success) {\n"
     "                root.unlocked(root.targetAction);\n"
     "                stopFingerPam();\n"
     "            }\n"
     "        }\n"
     "    }\n"
     "\n",
     "before"),
])
patch("LockScreen.qml", [
    ("                    lockContext.tryFingerUnlock();\n",
     "                    lockContext.tryFaceUnlock(); // [rice-recovery] howdy\n",
     "after"),
])
PY
