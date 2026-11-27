#!/usr/bin/env bash
# Terminal look: starship prompt, fastfetch layout, translucent kitty. Idempotent: safe to
# run again, e.g. after "./setup install" overwrote ~/.config/starship.toml and kitty.conf.
#   apply-terminal-look.sh          install / update
#   apply-terminal-look.sh --remove starship.toml back to ii's, fastfetch config and
#                                   kitty opacity removed
# The prompt itself is switched on in ~/.zshrc (eval "$(starship init zsh)"), which ii's
# installer never touches.
set -uo pipefail
O="$HOME/.local/share/ii-overlay"
STAR="$HOME/.config/starship.toml"
FF="$HOME/.config/fastfetch/config.jsonc"
KITTY="$HOME/.config/kitty/kitty.conf"
II_STAR="$HOME/.cache/dots-hyprland/dots/.config/starship.toml"
OPACITY="background_opacity 0.85"
MARK="# [rice-recovery] translucent background; Hyprland blurs what's behind it"

if [[ "${1:-}" == "--remove" ]]; then
  [[ -f "$II_STAR" ]] && cp -f "$II_STAR" "$STAR" && echo "starship.toml: ii's version restored"
  rm -f "$FF" && echo "fastfetch: config removed (built-in default again)"
  sed -i "\|^$MARK\$|d; /^background_opacity /d" "$KITTY" && echo "kitty: opaque again"
  pkill -USR1 -x kitty 2>/dev/null || true
  exit 0
fi

cp -f "$O/terminal/starship.toml" "$STAR" && echo "starship.toml installed"
mkdir -p "$(dirname "$FF")" && cp -f "$O/terminal/fastfetch.jsonc" "$FF" && echo "fastfetch config installed"

if [[ -f "$KITTY" ]]; then
  if grep -qx "$OPACITY" "$KITTY"; then echo "kitty: already translucent"
  else
    sed -i "\|^$MARK\$|d; /^background_opacity /d" "$KITTY"
    printf '\n%s\n%s\n' "$MARK" "$OPACITY" >> "$KITTY"
    echo "kitty: $OPACITY"
  fi
  pkill -USR1 -x kitty 2>/dev/null || true # running kitty windows reload their config
else
  echo "!! $KITTY not found"; exit 1
fi
