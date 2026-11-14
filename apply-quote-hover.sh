#!/usr/bin/env bash
# Show who said the desktop clock quote when hovering it. Idempotent; safe to
# run again after ii updates.
#   apply-quote-hover.sh           install / reinstall (upgrades older versions)
#   apply-quote-hover.sh --remove  restore ii's originals (from ~/.cache/dots-hyprland)
#
# Installs QuoteSourceTip.qml next to ii's clock files and puts it on the quote
# in both clock styles: DigitalClock.qml (the quote ClockText, the style in
# use) and CookieQuote.qml. Only one line is added to each; imports untouched.
# quote.sh writes ~/.local/state/ii-overlay/quote.json ({shown, character, anime});
# the tooltip only appears when "shown" equals the quote on screen.
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
CLOCK="${II_CLOCK_DIR:-$HOME/.config/quickshell/ii/modules/ii/background/widgets/clock}"
REPO_CLOCK="$HOME/.cache/dots-hyprland/dots/.config/quickshell/ii/modules/ii/background/widgets/clock"

if [[ "${1:-}" == "--remove" ]]; then
  for f in CookieQuote.qml DigitalClock.qml; do cp -f "$REPO_CLOCK/$f" "$CLOCK/$f"; done
  rm -f "$CLOCK/QuoteSourceTip.qml"
  echo "removed: clock files restored from $REPO_CLOCK"; exit 0
fi
for f in CookieQuote.qml DigitalClock.qml; do
  [[ -f "$CLOCK/$f" ]] || { echo "!! $CLOCK/$f not found"; exit 1; }
done
install -Dm644 "$O/quickshell/QuoteSourceTip.qml" "$CLOCK/QuoteSourceTip.qml"

python3 -I - "$CLOCK" "$REPO_CLOCK" <<'PY'
import sys, pathlib
clock, repo = map(pathlib.Path, sys.argv[1:3])
MARK = "[rice-recovery] quote source"
VERSION = "[rice-recovery] quote source v2"

def patch(name, anchor, line):
    p = clock / name
    text = p.read_text()
    if VERSION in text:
        print(f"already patched: {name}"); return
    if MARK in text:  # older version: start again from ii's original
        text = (repo / name).read_text(); print(f"upgrading older patch: {name}")
    n = text.count(anchor)
    if n != 1:
        sys.exit(f"!! {name}: expected anchor once, found {n}: {anchor!r}. Not patching.")
    text = text.replace(anchor, anchor + line)
    with open(p, "w") as f:   # in place, so Quickshell notices
        f.write(text)
    print(f"patched: {name}")

patch("DigitalClock.qml",
      "        text: Config.options.background.widgets.clock.quote.text\n        animateChange: false\n",
      "        QuoteSourceTip { quoteText: Config.options.background.widgets.clock.quote.text } // " + VERSION + "\n")
patch("CookieQuote.qml",
      "    readonly property string quoteText: Config.options.background.widgets.clock.quote.text\n",
      "    QuoteSourceTip { quoteText: root.quoteText } // " + VERSION + "\n")
PY
