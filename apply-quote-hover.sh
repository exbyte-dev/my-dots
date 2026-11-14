#!/usr/bin/env bash
# Show who said the desktop clock quote when hovering it. Idempotent; safe to
# run again after ii updates.
#   apply-quote-hover.sh           install / reinstall (upgrades older versions)
#   apply-quote-hover.sh --remove  restore ii's originals (from ~/.cache/dots-hyprland)
#
# Installs QuoteSourceTip.qml next to ii's clock files and puts it on the quote
# in both clock styles: DigitalClock.qml (the quote ClockText, the style in
# use) and CookieQuote.qml; imports untouched. The digital quote also wraps:
# fixed width (about 28x its font size, so the clock is always placed for
# the same size), at most 2 lines, "..." if still longer.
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
VERSION = "[rice-recovery] quote source v4"  # v4: wraps the digital quote (max 2 lines, 28x font size wide)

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
      "        // " + VERSION + ": wrap long quotes (max 2 lines) so they stay on screen\n"
      "        wrapMode: Text.WordWrap\n"
      "        maximumLineCount: 2\n"
      "        elide: Text.ElideRight\n"
      "        // Fixed width: the clock's size (ii uses it to place the clock when the\n"
      "        // wallpaper changes) no longer depends on which quote is showing.\n"
      "        Layout.preferredWidth: font.pixelSize * 28\n"
      "        Layout.maximumWidth: font.pixelSize * 28\n"
      "        QuoteSourceTip { quoteText: Config.options.background.widgets.clock.quote.text } // " + VERSION + "\n")
patch("CookieQuote.qml",
      "    readonly property string quoteText: Config.options.background.widgets.clock.quote.text\n",
      "    QuoteSourceTip { quoteText: root.quoteText } // " + VERSION + "\n")
PY
