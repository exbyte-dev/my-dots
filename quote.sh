#!/usr/bin/env bash
# Put a random quote (anime, plus philosophers/writers if enabled) under ii's desktop clock.
#   quote.sh          pick a new quote now (never the one already showing)
#   quote.sh --force  same, even when "Random quote" is off in Settings > Extras
#
# Quotes: ~/.local/share/ii-overlay/quotes/quotes.json (add your own:
#   {"text": "...", "character": "...", "anime": "...", "kind": "anime", "source": "mine"}
#   or for anyone else: "anime": "", "kind": "other"). Keep out quotes that mention god.
# Settings (~/.config/illogical-impulse/overlay.json, Settings > Extras):
#   quotes.enable        on/off (default on)
#   quotes.includeOther  also non-anime quotes (default on)
#   quotes.showSource    append "  ~ Character, Anime" (default off)
#   quotes.maxLength     longest quote allowed, in characters (default 140)
# Writes background.widgets.clock.quote.text in ii's config.json in place;
# ii notices and updates the clock. Also writes who said it to
# ~/.local/state/ii-overlay/quote.json (hover tooltip on the quote).
# Run automatically by wallpaper-rotate.sh.
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
LIST="$O/quotes/quotes.json"
SETTINGS="$HOME/.config/illogical-impulse/overlay.json"
CONFIG="$HOME/.config/illogical-impulse/config.json"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/ii-overlay"

text="$(python3 -I - "$LIST" "$SETTINGS" "$CONFIG" "${1:-}" <<'PY'
import json, random, sys
lst, settings, config, flag = sys.argv[1:5]
try:
    s = json.load(open(settings)).get("quotes", {})
except Exception:
    s = {}
if not s.get("enable", True) and flag != "--force":
    sys.exit(3)
maxlen = int(s.get("maxLength", 140))
show = bool(s.get("showSource", False))
include_other = bool(s.get("includeOther", True))
def render(q):
    if not show:
        return q["text"]
    who = q.get("character", "") + (", " + q["anime"] if q.get("anime") else "")
    return q["text"] + "  ~ " + who
quotes = [q for q in json.load(open(lst))
          if q.get("text") and len(q["text"]) <= maxlen
          and (include_other or q.get("kind", "anime") == "anime")]
if not quotes:
    sys.exit(4)
try:
    current = json.load(open(config))["background"]["widgets"]["clock"]["quote"]["text"]
except Exception:
    current = ""
choices = [q for q in quotes if render(q) != current] or quotes
q = random.choice(choices)
print(json.dumps({"shown": render(q), "character": q.get("character", ""), "anime": q.get("anime", "")}, ensure_ascii=False))
PY
)"
rc=$?
case $rc in
  0) ;;
  3) echo "random quote is off (Settings > Extras)"; exit 0 ;;
  4) echo "no quotes short enough in $LIST"; exit 1 ;;
  *) echo "could not pick a quote (exit $rc)"; exit 1 ;;
esac

# Who said it, for the hover tooltip on the quote (read by ii's patched CookieQuote.qml).
# Written first, so it is ready when the clock shows the new text.
mkdir -p "$STATE_DIR"
printf '%s\n' "$text" > "$STATE_DIR/quote.json"

shown="$(jq -r '.shown' <<<"$text")"
new="$(jq --arg t "$shown" '.background.widgets.clock.quote.text = $t | .background.widgets.clock.quote.enable = true' "$CONFIG")" \
  || { echo "could not update $CONFIG"; exit 1; }
printf '%s\n' "$new" > "$CONFIG"   # in place: same file, so ii's watcher reloads it
echo "$shown  ($(jq -r '.character + (if .anime != "" then ", " + .anime else "" end)' <<<"$text"))"
