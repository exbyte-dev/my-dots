#!/usr/bin/env bash
# [rice-recovery] Run glo-router.py with glorouter's own Python (its pipx venv),
# found through the shebang of the glorouter command. Always prints one JSON object.
# Source of truth: ~/.local/share/ii-overlay/glo/glo-router.sh
set -u
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="$(command -v glorouter 2>/dev/null || echo "$HOME/.local/bin/glorouter")"
PY=""
if [[ -e "$BIN" ]]; then
  PY="$(head -n1 "$(readlink -f "$BIN")" | sed -n 's/^#![[:space:]]*//p' | awk '{print $1}')"
fi
if [[ -z "$PY" || ! -x "$PY" ]]; then
  echo '{"ok": false, "error": "glorouter is not installed (pipx install glorouter)"}'
  exit 0
fi
exec "$PY" -I "$DIR/glo-router.py" "$@"
