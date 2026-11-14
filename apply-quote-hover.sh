#!/usr/bin/env bash
# Show who said the desktop clock quote when hovering it (ii's CookieQuote.qml).
# Idempotent; safe to run again after ii updates.
#   apply-quote-hover.sh           install / reinstall
#   apply-quote-hover.sh --remove  restore ii's original CookieQuote.qml (from ~/.cache/dots-hyprland)
#
# quote.sh writes ~/.local/state/ii-overlay/quote.json ({shown, character, anime}).
# The tooltip only appears when "shown" equals the text on screen, so a quote
# typed by hand in ii's settings never gets someone else's name.
set -uo pipefail
CLOCK="${II_CLOCK_DIR:-$HOME/.config/quickshell/ii/modules/ii/background/widgets/clock}"
REPO_CLOCK="$HOME/.cache/dots-hyprland/dots/.config/quickshell/ii/modules/ii/background/widgets/clock"

if [[ "${1:-}" == "--remove" ]]; then
  cp -f "$REPO_CLOCK/CookieQuote.qml" "$CLOCK/CookieQuote.qml"
  echo "removed: CookieQuote.qml restored from $REPO_CLOCK"; exit 0
fi
[[ -f "$CLOCK/CookieQuote.qml" ]] || { echo "!! $CLOCK/CookieQuote.qml not found"; exit 1; }

python3 -I - "$CLOCK/CookieQuote.qml" "$REPO_CLOCK/CookieQuote.qml" <<'PY'
import sys
path, repo = sys.argv[1:3]
MARK = "[rice-recovery] quote source"
VERSION = "[rice-recovery] quote source v1"
text = open(path).read()
if VERSION in text:
    print("already patched: CookieQuote.qml"); sys.exit(0)
if MARK in text:
    text = open(repo).read(); print("upgrading older patch: CookieQuote.qml")

edits = [
    ("import QtQuick\n",
     "import Quickshell // [rice-recovery] quote source v1\nimport Quickshell.Io\n",
     "after"),
    ("    readonly property string quoteText: Config.options.background.widgets.clock.quote.text\n",
     "\n"
     "    // [rice-recovery] quote source v1: hover the quote to see who said it.\n"
     "    // quote.sh writes ~/.local/state/ii-overlay/quote.json; shown only if it\n"
     "    // matches the text on screen.\n"
     "    property string sourceLabel: \"\"\n"
     "    function readQuoteSource() {\n"
     "        try {\n"
     "            const q = JSON.parse(quoteSourceFile.text());\n"
     "            root.sourceLabel = (q.shown === root.quoteText && q.character)\n"
     "                ? q.character + (q.anime ? \", \" + q.anime : \"\") : \"\";\n"
     "        } catch (e) {\n"
     "            root.sourceLabel = \"\";\n"
     "        }\n"
     "    }\n"
     "    onQuoteTextChanged: readQuoteSource()\n"
     "    FileView {\n"
     "        id: quoteSourceFile\n"
     "        path: Quickshell.env(\"HOME\") + \"/.local/state/ii-overlay/quote.json\"\n"
     "        watchChanges: true\n"
     "        onFileChanged: reload()\n"
     "        onLoaded: root.readQuoteSource()\n"
     "        onLoadFailed: root.sourceLabel = \"\"\n"
     "    }\n"
     "    HoverHandler {\n"
     "        id: quoteHover\n"
     "    }\n"
     "    StyledToolTip {\n"
     "        text: root.sourceLabel\n"
     "        extraVisibleCondition: quoteHover.hovered && root.sourceLabel !== \"\"\n"
     "    }\n",
     "after"),
]
for anchor, insert, where in edits:
    n = text.count(anchor)
    if n != 1:
        sys.exit(f"!! CookieQuote.qml: expected anchor once, found {n}: {anchor!r}. Not patching.")
    text = text.replace(anchor, anchor + insert if where == "after" else insert + anchor)
with open(path, "w") as f:   # in place, so Quickshell notices
    f.write(text)
print("patched: CookieQuote.qml")
PY
