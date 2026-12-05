#!/usr/bin/env bash
# Re-apply every personal tweak that ii's "./setup install" overwrites.
# Run it right after updating ii (see ~/rice-recovery/RECOVERY.md, "Updating safely").
#
#   post-update.sh          apply; idempotent, a second run changes nothing
#   post-update.sh --check  only report what would change (exit 1 if anything would)
#
# What it keeps in place:
#   - kitty uses zsh (ii ships "shell fish")
#   - Konsole uses zsh (ii ships its "Profile 1" with Command=/bin/fish)
#   - terminal look: starship prompt, fastfetch layout, translucent kitty
#   - launcher look: a roomier fuzzel with icons, colored from the wallpaper
#   - Chrome, VS Code, Claude Desktop, Antigravity: --password-store=kwallet6
#   - ii's gnome-keyring start line stays commented out (KWallet serves secrets)
#   - Hyprland's Secret portal uses KWallet
#   - the user D-Bus override that makes org.freedesktop.secrets start ksecretd
#   - gnome-keyring never starts, so ksecretd gets org.freedesktop.secrets at login:
#     its systemd units masked, its D-Bus activation blocked, its PAM lines in
#     /etc/pam.d/plasmalogin commented out (asks for sudo if needed)
#   - ii's easyeffects start line stays off while easyeffects isn't installed
#   - Settings > Extras page (visualizer, wallpaper rotation, meter, face unlock, startup apps)
#   - the network meter in the bar
#   - the Glo router pill in the bar (data balance, network mode buttons)
#   - Nearby music, synced lyrics, the bar's media pill with "heard today", the songrec 0.8 fix
#   - desktop cards (now playing + lyrics, GitHub) and the battery extras (Battery care toggle,
#     mouse/keyboard batteries in the battery popup)
#   - the redesigned bar (pill islands, clock centred, workspaces + load left, no window title,
#     Claude Code menu in place of the Gemini button)
#   - the app drawer on Super+Space (search, category chips, frequently used, icon grid)
#   - Howdy face unlock on ii's lock screen
#   - who said the clock quote, shown on hover
#   - Papirus icons (kde-material-you-colors config, Qt and GTK)
#   - one cursor theme: KDE (and through kded6, GTK) uses the one ii gives Hyprland
#   - the helper scripts hyprlock.conf calls (hyprlock is the fallback lock)
#   - explicit install marks ii demotes on every run (asks for sudo if needed)
# It never touches ~/.zshrc, ~/.config/hypr/custom/ or ii's config.json
# (the installer leaves those alone). hypridle.conf is personal too: ii's installer
# leaves hypridle.conf.new next to it, and section 8 below reminds you. Log: ~/rice-recovery/logs/post-update-<time>.log
set -uo pipefail

O="$HOME/.local/share/ii-overlay"
CHECK=false
[[ "${1:-}" == "--check" ]] && CHECK=true
LOG="$HOME/rice-recovery/logs/post-update-$(date +%Y%m%d-%H%M%S)$($CHECK && echo -check).log"
mkdir -p "$(dirname "$LOG")"
exec > >(tee "$LOG") 2>&1

changes=0; problems=0; shell_restart=false
ok()   { echo "ok     $*"; }
fix()  { changes=$((changes + 1)); if $CHECK; then echo "WOULD  $*"; else echo "FIX    $*"; fi; }
warn() { problems=$((problems + 1)); echo "!!     $*"; }
apply() { $CHECK || "$@"; }

echo "=== post-update $($CHECK && echo '(check only)') $(date -Is)"

# 1. kitty: zsh
K="$HOME/.config/kitty/kitty.conf"
if [[ ! -f "$K" ]]; then warn "$K missing"
elif grep -qx 'shell zsh' "$K"; then ok "kitty uses zsh"
elif grep -q '^shell ' "$K"; then fix "kitty: $(grep -m1 '^shell ' "$K") -> shell zsh"; apply sed -i 's/^shell .*/shell zsh/' "$K"
else fix "kitty: add 'shell zsh'"; $CHECK || echo 'shell zsh' >> "$K"; fi

# 1a. Konsole: zsh (kde-material-you-colors only rewrites the ColorScheme line, so this sticks)
KP="$HOME/.local/share/konsole/Profile 1.profile"
if [[ ! -f "$KP" ]]; then warn "$KP missing"
elif grep -qx 'Command=/bin/zsh' "$KP"; then ok "Konsole uses zsh"
elif grep -q '^Command=' "$KP"; then fix "Konsole: $(grep -m1 '^Command=' "$KP") -> Command=/bin/zsh"; apply sed -i 's|^Command=.*|Command=/bin/zsh|' "$KP"
else fix "Konsole: add Command=/bin/zsh"; $CHECK || sed -i 's|^\[General\]$|[General]\nCommand=/bin/zsh|' "$KP"; fi

# 1b. terminal look: starship prompt (ii ships its own starship.toml), fastfetch, kitty opacity
if cmp -s "$O/terminal/starship.toml" "$HOME/.config/starship.toml" \
   && cmp -s "$O/terminal/fastfetch.jsonc" "$HOME/.config/fastfetch/config.jsonc" \
   && grep -qx 'background_opacity 0.85' "$K" 2>/dev/null; then ok "terminal look (starship, fastfetch, kitty opacity)"
else
  fix "install the terminal look (starship, fastfetch, kitty opacity)"
  $CHECK || "$O/apply/terminal-look.sh" || warn "apply/terminal-look.sh failed"
fi
grep -q 'starship init zsh' "$HOME/.zshrc" 2>/dev/null || warn "~/.zshrc doesn't start starship (eval \"\$(starship init zsh)\"); see backups/20261127-terminal-look"

# 1c. launcher look: fuzzel (ii ships its own fuzzel.ini and matugen fuzzel template)
if cmp -s "$O/launcher/fuzzel.ini" "$HOME/.config/fuzzel/fuzzel.ini" \
   && cmp -s "$O/launcher/fuzzel_theme.ini" "$HOME/.config/matugen/templates/fuzzel/fuzzel_theme.ini"; then ok "launcher look (fuzzel)"
else
  fix "install the launcher look (fuzzel)"
  $CHECK || "$O/apply/launcher-look.sh" || warn "apply/launcher-look.sh failed"
fi

# 2. password store for Chromium/Electron apps (read by their launchers in both sessions)
for f in chrome-flags.conf code-flags.conf claude-desktop-flags.conf antigravity-ide-flags.conf; do
  p="$HOME/.config/$f"
  if grep -qx -- '--password-store=kwallet6' "$p" 2>/dev/null; then ok "$f: kwallet6"
  elif grep -q -- '--password-store=' "$p" 2>/dev/null; then
    fix "$f: $(grep -o -- '--password-store=[A-Za-z0-9_-]*' "$p" | head -1) -> kwallet6"
    apply sed -i 's/--password-store=[A-Za-z0-9_-]*/--password-store=kwallet6/' "$p"
  else fix "$f: add --password-store=kwallet6"; $CHECK || echo '--password-store=kwallet6' >> "$p"; fi
done

# 3. ii must not start gnome-keyring (any active line in ~/.config/hypr/hyprland/)
H="$HOME/.config/hypr/hyprland"
active="$(grep -rnE '^\s*[^-[:space:]].*gnome-keyring-daemon' "$H" 2>/dev/null)"
if [[ -n "$active" ]]; then
  while IFS=: read -r file line _; do
    fix "comment out gnome-keyring start: ${file#"$HOME"/}:$line"
    apply sed -i "${line}s|^\(\s*\)|\1-- [rice-recovery] disabled, KWallet serves secrets: |" "$file"
  done <<<"$active"
elif grep -rq 'gnome-keyring-daemon' "$H" 2>/dev/null; then ok "ii's gnome-keyring line is commented out"
else ok "ii no longer starts gnome-keyring (line gone upstream)"; fi

# 3b. ii starts easyeffects at login. It isn't installed here, so that start only fails;
#     keep the line off, and turn it back on once easyeffects is installed.
EE_MARK='-- [rice-recovery] disabled, easyeffects not installed: '
ee_on="$(grep -rnE '^\s*hl\.exec_cmd\("easyeffects ' "$H" 2>/dev/null)"
ee_off="$(grep -rnF -e "$EE_MARK" "$H" 2>/dev/null)"
if command -v easyeffects >/dev/null 2>&1; then
  if [[ -n "$ee_off" ]]; then
    while IFS=: read -r file line _; do
      fix "easyeffects is installed now: re-enable ii's start line ${file#"$HOME"/}:$line"
      apply sed -i "${line}s|-- \[rice-recovery\] disabled, easyeffects not installed: ||" "$file"
    done <<<"$ee_off"
  else ok "easyeffects installed, ii starts it"; fi
elif [[ -n "$ee_on" ]]; then
  while IFS=: read -r file line _; do
    fix "comment out ii's easyeffects start (not installed): ${file#"$HOME"/}:$line"
    apply sed -i "${line}s|^\(\s*\)|\1$EE_MARK|" "$file"
  done <<<"$ee_on"
else ok "ii's easyeffects start is off (not installed)"; fi

# 4. Secret portal -> KWallet in Hyprland
P="$HOME/.config/xdg-desktop-portal/hyprland-portals.conf"
if [[ ! -f "$P" ]]; then warn "$P missing (ii changed its portal setup?)"
elif grep -qE '^\s*org\.freedesktop\.impl\.portal\.Secret\s*=\s*kwallet\s*$' "$P"; then ok "Secret portal = kwallet"
elif grep -q 'org.freedesktop.impl.portal.Secret' "$P"; then fix "Secret portal -> kwallet"; apply sed -i 's/^\s*org\.freedesktop\.impl\.portal\.Secret\s*=.*/org.freedesktop.impl.portal.Secret = kwallet/' "$P"
elif grep -q '^\[preferred\]' "$P"; then fix "add Secret portal = kwallet"; apply sed -i '/^\[preferred\]/a org.freedesktop.impl.portal.Secret = kwallet' "$P"
else warn "$P has no [preferred] section; not editing"; fi

# 5. D-Bus activation of org.freedesktop.secrets -> ksecretd (ii doesn't touch this; check anyway)
D="$HOME/.local/share/dbus-1/services/org.freedesktop.secrets.service"
if grep -qx 'Exec=/usr/bin/ksecretd' "$D" 2>/dev/null; then ok "D-Bus override for org.freedesktop.secrets"
else fix "recreate $D"; $CHECK || { mkdir -p "$(dirname "$D")"; printf '[D-BUS Service]\nName=org.freedesktop.secrets\nExec=/usr/bin/ksecretd\n' > "$D"; }; fi

# 5b. The override above only helps when nobody owns org.freedesktop.secrets yet.
#     gnome-keyring (systemd socket, PAM auto_start) used to grab it first at login,
#     so everything saved from Nov 14 to Nov 24 went there. Keep it from starting at all.
for u in gnome-keyring-daemon.socket gnome-keyring-daemon.service; do
  if [[ "$(systemctl --user is-enabled "$u" 2>/dev/null)" == masked ]]; then ok "$u masked"
  else fix "mask $u"; apply systemctl --user mask "$u"; fi
done
GKD="$HOME/.local/share/dbus-1/services/org.gnome.keyring.service"
if grep -qx 'Exec=/bin/false' "$GKD" 2>/dev/null; then ok "D-Bus override blocks org.gnome.keyring"
else fix "recreate $GKD"; $CHECK || { mkdir -p "$(dirname "$GKD")"; printf '[D-BUS Service]\nName=org.gnome.keyring\n# [rice-recovery] KWallet serves secrets; never let D-Bus start gnome-keyring.\nExec=/bin/false\n' > "$GKD"; }; fi
PAMF=/etc/pam.d/plasmalogin
PAM_RE='^\s*-?(auth|password|session)\s+\S+\s+pam_gnome_keyring\.so'
if [[ ! -f "$PAMF" ]]; then warn "$PAMF missing (login manager changed?); check its PAM file for pam_gnome_keyring.so"
elif grep -qE "$PAM_RE" "$PAMF"; then
  fix "comment out pam_gnome_keyring.so in $PAMF (backup: $PAMF.bak-keyring)"
  apply sudo sh -c "cp -n '$PAMF' '$PAMF.bak-keyring' && sed -i -E 's/($PAM_RE.*)\$/# [rice-recovery] KWallet serves secrets: \\1/' '$PAMF'"
else ok "PAM doesn't start gnome-keyring"; fi
# Who really serves secrets right now (only meaningful inside a graphical session).
# ksecretd claims the name only when it starts (at login, via pam_kwallet). While one
# runs, a second one started by D-Bus just quits, so a free name stays free (and apps
# asking for secrets hang 25 s) until the next login.
if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
  owner="$(busctl --user status org.freedesktop.secrets 2>/dev/null | sed -n 's/^Comm=//p')"
  relogin="log out and back in (ksecretd claims the name when it starts)"
  case "$owner" in
    ksecretd) ok "org.freedesktop.secrets is served by ksecretd" ;;
    gnome-keyring*)
      # A quick re-login (under 10 s, logind's UserStopDelaySec) keeps the systemd user
      # manager alive, and the gnome-keyring it runs. Masked, so once stopped it stays so.
      if systemctl --user -q is-active gnome-keyring-daemon.service; then
        fix "stop gnome-keyring left running from before it was masked"
        apply systemctl --user stop gnome-keyring-daemon.service
      fi
      warn "org.freedesktop.secrets was served by gnome-keyring, not ksecretd: $relogin" ;;
    "")
      if pgrep -x ksecretd >/dev/null; then warn "nobody serves org.freedesktop.secrets (apps asking for secrets hang): $relogin"
      else ok "org.freedesktop.secrets not running yet (D-Bus starts ksecretd on first use)"; fi ;;
    *) warn "org.freedesktop.secrets is served by '$owner', not ksecretd: new secrets land there; see RECOVERY.md section 4" ;;
  esac
fi

# 6a. Settings > Extras page + the OverlaySettings singleton the extras read (must come first)
IIQ="$HOME/.config/quickshell/ii"
if grep -qF '// [rice-recovery] extras' "$IIQ/settings.qml" 2>/dev/null \
   && cmp -s "$O/quickshell/OverlaySettings.qml" "$IIQ/modules/common/OverlaySettings.qml" \
   && cmp -s "$O/quickshell/ExtrasConfig.qml" "$IIQ/modules/settings/ExtrasConfig.qml"; then ok "Settings > Extras page"
else
  fix "add the Extras page to ii's settings"
  $CHECK || "$O/apply/settings.sh" || warn "apply/settings.sh failed (ii's settings.qml changed upstream?)"
fi

# 6. network meter in the bar
BAR="$HOME/.config/quickshell/ii/modules/ii/bar"
if grep -qF '// [rice-recovery] network meter v2' "$BAR/BarContent.qml" 2>/dev/null && cmp -s "$O/quickshell/NetworkSpeed.qml" "$BAR/NetworkSpeed.qml"; then ok "network meter in the bar"
else
  fix "install the network meter into the bar"
  if ! $CHECK; then "$O/apply/netspeed.sh" || warn "apply/netspeed.sh failed (BarContent.qml changed upstream?)"; shell_restart=true; fi
fi

# 6a1. Glo router pill (needs 6a: OverlaySettings). The bar loads it by file name, so order vs 6a2 doesn't matter.
if cmp -s "$O/quickshell/GloRouter.qml" "$IIQ/services/GloRouter.qml" \
   && cmp -s "$O/quickshell/GloRouterPill.qml" "$BAR/GloRouterPill.qml"; then ok "Glo router pill in the bar"
else
  fix "install the Glo router pill into the bar"
  $CHECK || "$O/apply/glo.sh" || warn "apply/glo.sh failed (ii's services/ or bar/ moved upstream?)"
fi

# 6a3. Nearby music + lyrics + media pill (needs 6a). Must come before 6a2: the bar uses OverlayMedia.qml.
TOGGLES="$IIQ/modules/ii/sidebarRight/quickToggles"
same() { cmp -s "$O/quickshell/$1" "$2"; }
if same NearbyMusic.qml "$IIQ/services/NearbyMusic.qml" && same Lyrics.qml "$IIQ/services/Lyrics.qml" \
   && same OverlayMedia.qml "$BAR/OverlayMedia.qml" && same NearbyMusicToggle.qml "$IIQ/modules/common/models/quickToggles/NearbyMusicToggle.qml" \
   && same AndroidNearbyMusicToggle.qml "$TOGGLES/androidStyle/AndroidNearbyMusicToggle.qml" \
   && grep -qF 'roleValue: "nearbyMusic"; AndroidNearbyMusicToggle { // [rice-recovery] toggle' "$TOGGLES/androidStyle/AndroidToggleDelegateChooser.qml" 2>/dev/null \
   && grep -qF '# [rice-recovery] songrec 0.8 prints compact JSON' "$IIQ/scripts/musicRecognition/recognize-music.sh" 2>/dev/null; then ok "Nearby music, lyrics, media pill"
else
  fix "install Nearby music, lyrics and the media pill"
  $CHECK || "$O/apply/music.sh" || warn "apply/music.sh failed (ii's quick toggles or recognize-music.sh changed upstream?)"
fi

# 6a4. desktop cards (needs 6a3)
desktop_ok=true
for f in "$O"/quickshell/overlayDesktop/*.qml; do cmp -s "$f" "$IIQ/modules/ii/overlayDesktop/$(basename "$f")" || desktop_ok=false; done
if $desktop_ok && same DevStats.qml "$IIQ/services/DevStats.qml" \
   && grep -qF '[rice-recovery] desktop cards' "$IIQ/modules/ii/background/Background.qml" 2>/dev/null \
   && ! grep -qF '[rice-recovery] desktop cards' "$IIQ/panelFamilies/IllogicalImpulseFamily.qml" 2>/dev/null; then ok "desktop cards"
else
  fix "install the desktop cards"
  $CHECK || "$O/apply/desktop.sh" || warn "apply/desktop.sh failed (ii's Background.qml changed upstream?)"
fi

# 6a5. battery extras: Battery care toggle + peripheral batteries in the battery popup
if same BatteryCare.qml "$IIQ/services/BatteryCare.qml" && same PeripheralBatteries.qml "$BAR/PeripheralBatteries.qml" \
   && same BatteryCareToggle.qml "$IIQ/modules/common/models/quickToggles/BatteryCareToggle.qml" \
   && same AndroidBatteryCareToggle.qml "$TOGGLES/androidStyle/AndroidBatteryCareToggle.qml" \
   && grep -qF '[rice-recovery] mouse/keyboard batteries' "$BAR/BatteryPopup.qml" 2>/dev/null \
   && grep -qF 'roleValue: "batteryCare"; AndroidBatteryCareToggle { // [rice-recovery] toggle' "$TOGGLES/androidStyle/AndroidToggleDelegateChooser.qml" 2>/dev/null; then ok "battery extras"
else
  fix "install the battery extras"
  $CHECK || "$O/apply/battery.sh" || warn "apply/battery.sh failed (ii's BatteryPopup.qml or quick toggles changed upstream?)"
fi
if "$O/apply/battery-care.sh" --check; then ok "Battery care can change the charge limit (udev rule in place)"
else ok "Battery care not set up yet (optional, once: $O/apply/battery-care.sh)"; fi

# 6a6. speaker/mic sliders in the sidebar: device switcher + per-app volumes (patches QuickSliders.qml)
SR="$IIQ/modules/ii/sidebarRight"
if same OverlayAudioSlider.qml "$SR/OverlayAudioSlider.qml" \
   && [[ "$(grep -cF '[rice-recovery] devices + app volumes' "$SR/QuickSliders.qml" 2>/dev/null)" == 2 ]]; then ok "audio devices + app volumes in the sidebar sliders"
else
  fix "add audio devices + app volumes to the sidebar sliders"
  $CHECK || "$O/apply/audio.sh" || warn "apply/audio.sh failed (ii's QuickSliders.qml changed upstream?). The plain sliders still work."
fi

# 6a7. app drawer (patches IllogicalImpulseFamily.qml; its Super+Space bind lives in hypr/custom, which ii leaves alone)
if grep -qF '[rice-recovery] app drawer' "$IIQ/panelFamilies/IllogicalImpulseFamily.qml" 2>/dev/null \
   && diff -rq "$O/quickshell/overlayAppDrawer" "$IIQ/modules/ii/overlayAppDrawer" >/dev/null 2>&1; then ok "app drawer"
else
  fix "install the app drawer"
  $CHECK || "$O/apply/app-drawer.sh" || warn "apply/app-drawer.sh failed (ii's IllogicalImpulseFamily.qml changed upstream?). Super+Space falls back to fuzzel."
fi

# 6a2. redesigned bar: Bar.qml uses OverlayBarContent.qml (needs 6 and 6a: NetworkSpeed, OverlaySettings)
if grep -qF '[rice-recovery] bar redesign v1' "$BAR/Bar.qml" 2>/dev/null && cmp -s "$O/quickshell/OverlayBarContent.qml" "$BAR/OverlayBarContent.qml" \
   && cmp -s "$O/quickshell/ClaudeCodeButton.qml" "$BAR/ClaudeCodeButton.qml" \
   && cmp -s "$O/quickshell/PrivacyIndicator.qml" "$BAR/PrivacyIndicator.qml"; then ok "redesigned bar"
else
  fix "install the redesigned bar"
  $CHECK || "$O/apply/bar-layout.sh" || warn "apply/bar-layout.sh failed (ii's Bar.qml changed upstream?). The stock bar still works."
fi

# 6b. Howdy face unlock on ii's lock screen (patches ii's lock QML; Quickshell hot-reloads it)
LOCK="$HOME/.config/quickshell/ii/modules/common/panels/lock"
if grep -qF '[rice-recovery] howdy v2' "$LOCK/LockContext.qml" 2>/dev/null && grep -qF '[rice-recovery] howdy v2' "$LOCK/LockScreen.qml" 2>/dev/null \
   && cmp -s "$O/quickshell/howdy.conf" "$LOCK/pam/howdy.conf"; then ok "Howdy face unlock on the lock screen"
else
  fix "add Howdy face unlock to ii's lock screen"
  $CHECK || "$O/apply/howdy-lock.sh" || warn "apply/howdy-lock.sh failed (ii's lock code changed upstream?). Password unlock still works."
fi

# 6b2. who said the clock quote, on hover (patches ii's CookieQuote.qml)
CQ="$HOME/.config/quickshell/ii/modules/ii/background/widgets/clock/CookieQuote.qml"
if grep -qF '[rice-recovery] quote source v4' "$CQ" 2>/dev/null && grep -qF '[rice-recovery] quote source v4' "$(dirname "$CQ")/DigitalClock.qml" 2>/dev/null && cmp -s "$O/quickshell/QuoteSourceTip.qml" "$(dirname "$CQ")/QuoteSourceTip.qml"; then ok "quote source on hover"
else
  fix "add 'who said it' hover to the clock quote"
  $CHECK || "$O/apply/quote-hover.sh" || warn "apply/quote-hover.sh failed (ii's CookieQuote.qml changed upstream?)"
fi

# 6c. Papirus icons: kde-material-you-colors re-applies its icon setting on every wallpaper change
KM="$HOME/.config/kde-material-you-colors/config.conf"
if [[ ! -f "$KM" ]]; then warn "$KM missing"
elif grep -qx 'iconsdark = Papirus-Dark' "$KM" && grep -qx 'iconslight = Papirus-Light' "$KM"; then ok "kde-material-you-colors uses Papirus"
else fix "kde-material-you-colors icons -> Papirus"; apply sed -i 's/^iconslight = .*/iconslight = Papirus-Light/; s/^iconsdark = .*/iconsdark = Papirus-Dark/' "$KM"; fi
if [[ "$(kreadconfig6 --file kdeglobals --group Icons --key Theme)" == "Papirus-Dark" ]]; then ok "Qt icon theme Papirus-Dark"
else fix "Qt icon theme -> Papirus-Dark"; apply /usr/lib/plasma-changeicons Papirus-Dark; fi
# GTK is set directly: its usual sync (kded6) is stopped by ii in Hyprland.
gtk_ini_other="$(grep -h '^gtk-icon-theme-name=' "$HOME"/.config/gtk-{3,4}.0/settings.ini 2>/dev/null | grep -v '=Papirus-Dark$')"
if [[ "$(gsettings get org.gnome.desktop.interface icon-theme)" == "'Papirus-Dark'" && -z "$gtk_ini_other" ]]; then ok "GTK icon theme Papirus-Dark"
else
  fix "GTK icon theme -> Papirus-Dark"
  apply gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark'
  for f in "$HOME"/.config/gtk-{3,4}.0/settings.ini; do [[ -f "$f" ]] && apply sed -i 's/^gtk-icon-theme-name=.*/gtk-icon-theme-name=Papirus-Dark/' "$f"; done
fi

# 6d. One cursor: KDE's theme (kded6 copies it to GTK and gsettings) = the one ii gives
#     Hyprland in hyprland/execs.lua. custom/env.lua sets it for X11 apps; never edited here.
hc="$(grep -oE 'hyprctl setcursor [^ "]+' "$H/execs.lua" 2>/dev/null | head -1 | awk '{print $3}')"
kc="$(kreadconfig6 --file kcminputrc --group Mouse --key cursorTheme)"
ec="$(grep -oE 'XCURSOR_THEME", "[^"]+' "$HOME/.config/hypr/custom/env.lua" 2>/dev/null | sed 's/.*"//')"
if [[ -z "$hc" ]]; then warn "ii no longer sets the cursor in hyprland/execs.lua; check the cursor theme by hand"
else
  if [[ "$kc" == "$hc" ]]; then ok "KDE/GTK cursor = Hyprland cursor ($hc)"
  else fix "KDE/GTK cursor ${kc:-breeze_cursors} -> $hc (same as Hyprland)"; apply kwriteconfig6 --notify --file kcminputrc --group Mouse --key cursorTheme "$hc"; fi
  [[ -n "$ec" && "$ec" != "$hc" ]] && warn "custom/env.lua sets XCURSOR_THEME=$ec but ii's Hyprland cursor is now $hc; change env.lua"
fi

# 7. explicit install marks (ii's yay --asdeps demotes already-installed packages on every run)
TS="$(cat "$HOME/rice-recovery/backups/LATEST" 2>/dev/null)"
EX="$HOME/rice-recovery/backups/$TS/system/explicit.txt"
if [[ -f "$EX" ]]; then
  mapfile -t demoted < <(comm -12 <(sort "$EX") <(pacman -Qqd | sort))
  if (( ${#demoted[@]} )); then fix "restore explicit marks: ${demoted[*]}"; apply sudo pacman -D --asexplicit "${demoted[@]}"
  else ok "explicit install marks"; fi
else warn "Phase 1 package list not found ($EX)"; fi
[[ "$(pacman-conf IgnoreGroup)" == *illogical-impulse* ]] && ok "IgnoreGroup = illogical-impulse" || warn "IgnoreGroup = illogical-impulse missing from /etc/pacman.conf (see steps/31-post-install.sh)"

# 8. things to look at by hand
for f in hyprlock.conf.new hypridle.conf.new; do
  [[ -f "$HOME/.config/hypr/$f" ]] && warn "ii left ~/.config/hypr/$f (compare with ${f%.new}, then delete it)"
done
# hyprlock is the fallback lock (hypridle uses it when the ii shell is down): the
# scripts its labels call must exist. ii's installer once left them out.
for s in $(grep -oE '/hypr/hyprlock/[A-Za-z0-9_.-]+\.sh' "$HOME/.config/hypr/hyprlock.conf" 2>/dev/null | sort -u); do
  src="$HOME/.cache/dots-hyprland/dots/.config$s"
  if [[ -x "$HOME/.config$s" ]]; then ok "hyprlock script ~/.config$s"
  elif [[ -f "$src" ]]; then fix "restore ~/.config$s from ii's cache"; apply install -Dm 755 "$src" "$HOME/.config$s"
  else warn "hyprlock.conf calls ~/.config$s, which is missing (and not in ~/.cache/dots-hyprland)"; fi
done
raw="$(cd "$HOME" && Hyprland --verify-config -c "$HOME/.config/hypr/hyprland.lua" 2>&1 | sed 's/\x1b\[[0-9;]*m//g')"
if ! grep -q 'Config parsing result' <<<"$raw"; then
  warn "could not run 'Hyprland --verify-config': $(tail -1 <<<"$raw")"
else
  v="$(sed -n '/Config parsing result/,$p' <<<"$raw" | grep -v '^\s*$' | tail -n +2)"
  [[ "$v" == "config ok" ]] && ok "Hyprland config ok" || { warn "Hyprland config has errors:"; echo "$v" | sed 's/^/         /'; }
fi

# 9. restart the ii shell so bar changes show (only inside Hyprland)
if $shell_restart && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
  echo "restarting the ii shell"
  pkill -x qs; sleep 1
  hyprctl dispatch 'hl.dsp.exec_cmd("qs -c ii")' >/dev/null
fi

echo
if $CHECK; then
  echo "=== $changes would change, $problems need attention"
  (( changes == 0 && problems == 0 ))
else
  echo "=== $changes fixed, $problems need attention. Log: $LOG"
  (( problems == 0 ))
fi
