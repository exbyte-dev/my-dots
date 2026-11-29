#!/usr/bin/env bash
# Nearby music (continuous song recognition), synced lyrics and the bar's media pill with
# "heard today", installed into ii. Idempotent: safe to run again, e.g. after "./setup install".
#   apply-music.sh          install / update
#   apply-music.sh --remove take it out (restores ii's own files from ~/.cache/dots-hyprland)
# Also fixes ii's recognize-music.sh for songrec 0.8 (compact JSON, so "Recognize music" never matched),
# and adds a synced-lyrics strip to ii's media card (OverlayCardLyrics.qml; patches PlayerControl.qml
# and MediaControls.qml, which "./setup install" overwrites, so post-update.sh re-runs this).
# Needs OverlaySettings (apply-settings.sh). The bar uses OverlayMedia.qml (apply-bar-layout.sh).
# Scripts stay in the overlay: music/nearby-listen.py (mic buffer + songrec), music/lyrics.py (lrclib.net).
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
II="${II_DIR:-$HOME/.config/quickshell/ii}"
REPO_II="$HOME/.cache/dots-hyprland/dots/.config/quickshell/ii"
BAR="$II/modules/ii/bar"
MODELS="$II/modules/common/models/quickToggles"
ANDROID="$II/modules/ii/sidebarRight/quickToggles/androidStyle"
RECOG="$II/scripts/musicRecognition/recognize-music.sh"
MARK="# [rice-recovery] songrec 0.8 prints compact JSON"
MEDIA="$II/modules/ii/mediaControls"

restore() { # restore an ii file from the repo copy
  [[ -f "$REPO_II/$1" ]] && cp -f "$REPO_II/$1" "$II/$1"
}

patch_card() { # patch_card add|remove: synced lyrics strip in ii's media card (OverlayCardLyrics.qml)
  python3 -I - "$MEDIA/PlayerControl.qml" "$MEDIA/MediaControls.qml" "$1" <<'PY'
import sys
player_path, controls_path, mode = sys.argv[1:4]
TAG = " // [rice-recovery] lyrics strip (apply-music.sh)"
PROP_ANCHOR = "    property real radius\n"
PROP = "    property real overlayLyricsHeight: overlayLyrics.item?.extraHeight ?? 0" + TAG + "\n"
ROW_ANCHOR = "        RowLayout {\n            anchors.fill: parent\n            anchors.margins: 13\n"
MARGIN = "            anchors.bottomMargin: 13 + root.overlayLyricsHeight" + TAG + "\n"
LOADER = ("        Loader {" + TAG + "\n"
          "            id: overlayLyrics\n"
          "            anchors {\n"
          "                left: parent.left\n"
          "                right: parent.right\n"
          "                bottom: parent.bottom\n"
          "                margins: 13\n"
          "            }\n"
          "            source: \"OverlayCardLyrics.qml\"\n"
          "            onLoaded: {\n"
          "                item.player = Qt.binding(() => root.player);\n"
          "                item.colors = Qt.binding(() => root.blendedColors);\n"
          "            }\n"
          "        }\n\n")
HEIGHT = "                        implicitHeight: root.widgetHeight\n"
HEIGHT_NEW = "                        implicitHeight: root.widgetHeight + overlayLyricsHeight" + TAG + "\n"

player = open(player_path).read()
controls = open(controls_path).read()
new_player = player.replace(PROP, "").replace(MARGIN, "").replace(LOADER, "")
new_controls = controls.replace(HEIGHT_NEW, HEIGHT)
if mode == "add":
    # check everything first, so the card is never half-patched
    if new_player.count(PROP_ANCHOR) != 1 or new_player.count(ROW_ANCHOR) != 1 or new_controls.count(HEIGHT) != 1:
        sys.exit("!! PlayerControl.qml / MediaControls.qml changed upstream: lyrics strip not added")
    new_player = new_player.replace(PROP_ANCHOR, PROP_ANCHOR + PROP)
    new_player = new_player.replace(ROW_ANCHOR, LOADER + ROW_ANCHOR + MARGIN)
    new_controls = new_controls.replace(HEIGHT, HEIGHT_NEW)
if (new_player, new_controls) != (player, controls):
    open(player_path, "w").write(new_player)
    open(controls_path, "w").write(new_controls)
    print("media card: lyrics strip " + ("added" if mode == "add" else "removed"))
PY
}

if [[ "${1:-}" == "--remove" ]]; then
  patch_card remove   # the loader first, so it never names a missing file
  rm -f "$MEDIA/OverlayCardLyrics.qml"
  python3 -I "$O/lib/quick-toggle.py" remove nearbyMusic "$II"
  rm -f "$II/services/NearbyMusic.qml" "$II/services/Lyrics.qml" "$BAR/OverlayMedia.qml" \
        "$MODELS/NearbyMusicToggle.qml" "$ANDROID/AndroidNearbyMusicToggle.qml"
  restore scripts/musicRecognition/recognize-music.sh
  echo "Nearby music removed (run apply-bar-layout.sh --remove too if the redesigned bar still names OverlayMedia)"
  exit 0
fi

[[ -f "$II/modules/common/OverlaySettings.qml" ]] || { echo "!! OverlaySettings.qml missing: run apply-settings.sh first"; exit 1; }

# One-time cleanup of the first version, which edited ii's own files directly
grep -q 'NearbyMusic' "$BAR/Media.qml" 2>/dev/null && restore modules/ii/bar/Media.qml && echo "Media.qml: restored ii's version"
grep -q 'property JsonObject nearby' "$II/modules/common/Config.qml" 2>/dev/null && restore modules/common/Config.qml && echo "Config.qml: restored ii's version"
grep -q 'Nearby music' "$II/modules/settings/ServicesConfig.qml" 2>/dev/null && restore modules/settings/ServicesConfig.qml && echo "ServicesConfig.qml: restored ii's version"
rm -f "$II/scripts/musicRecognition/recognize-once.sh"

chmod +x "$O/music/nearby-listen.py" "$O/music/lyrics.py"
# services first, so nothing ever names a missing type
install -Dm644 "$O/quickshell/NearbyMusic.qml" "$II/services/NearbyMusic.qml"
install -Dm644 "$O/quickshell/Lyrics.qml" "$II/services/Lyrics.qml"
install -Dm644 "$O/quickshell/NearbyMusicToggle.qml" "$MODELS/NearbyMusicToggle.qml"
install -Dm644 "$O/quickshell/AndroidNearbyMusicToggle.qml" "$ANDROID/AndroidNearbyMusicToggle.qml"
install -Dm644 "$O/quickshell/OverlayMedia.qml" "$BAR/OverlayMedia.qml"
python3 -I "$O/lib/quick-toggle.py" add nearbyMusic AndroidNearbyMusicToggle "$II" || exit 1
# synced lyrics in ii's media card: the strip first, then the patch that loads it
install -Dm644 "$O/quickshell/OverlayCardLyrics.qml" "$MEDIA/OverlayCardLyrics.qml"
patch_card add || exit 1

# recognize-music.sh: match songrec 0.8's compact JSON ("matches":[{ ... }) and only real matches
if [[ -f "$RECOG" ]] && ! grep -qF "$MARK" "$RECOG"; then
  grep -q 'grep -qE' "$RECOG" && restore scripts/musicRecognition/recognize-music.sh # drop an unmarked earlier fix
  python3 -I - "$RECOG" "$MARK" <<'PY'
import sys
path, mark = sys.argv[1:3]
text = open(path).read()
old = """    if echo "$line" | grep -q '"matches": \\['; then"""
new = """    if echo "$line" | grep -qE '"matches": ?\\[\\{'; then """ + mark
if text.count(old) != 1:
    sys.exit("!! recognize-music.sh: the line to fix wasn't found (ii changed it upstream?). Not patching.")
open(path, "w").write(text.replace(old, new))
print("recognize-music.sh: fixed for songrec 0.8")
PY
fi
echo "Nearby music + lyrics installed"
