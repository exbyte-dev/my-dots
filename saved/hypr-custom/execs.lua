-- [rice-recovery] Keep KWallet as the only secret store, same as in Plasma.
-- ii's own gnome-keyring line in hyprland/execs.lua is commented out;
-- ~/.local/share/ii-overlay/post-update.sh re-does that after ii updates.
hl.on("hyprland.start", function ()
    -- Open the wallet with the login password that pam_kwallet5 handed over.
    hl.exec_cmd("/usr/lib/pam_kwallet_init")
    -- Serve org.freedesktop.secrets (Zen, Bitwarden, gh, ...) from KWallet.
    hl.exec_cmd("/usr/bin/ksecretd")

    -- Papirus icons for GTK apps. Qt gets them from kde-material-you-colors, but the
    -- GTK side is normally synced by kded6, which ii stops in Hyprland.
    hl.exec_cmd("gsettings set org.gnome.desktop.interface icon-theme Papirus-Dark")

    -- Bottom audio visualizer (supervised; Super+Alt+V toggles).
    hl.exec_cmd("$HOME/.local/share/ii-overlay/visualizer/run.sh --loop")

    -- Random wallpaper from ~/Pictures/Wallpapers at login, then every 30 minutes.
    hl.exec_cmd("$HOME/.local/share/ii-overlay/bin/wallpaper-rotate.sh --loop")

    -- Startup apps (Thunderbird, ...): edit them in Settings > Extras > Startup apps.
    hl.exec_cmd("$HOME/.local/share/ii-overlay/bin/autostart.sh")

    -- input-remapper: load the autoload presets (e.g. "maus" for the MX Anywhere 2S).
    -- Plasma did this via the XDG autostart entry, which Hyprland doesn't run.
    hl.exec_cmd("input-remapper-control --command stop-all && input-remapper-control --command autoload")

    -- KDE Connect daemon (phone link; the Glo pill's balance SMS needs it too).
    -- Its XDG autostart entry is skipped under Hyprland. kdeconnectd is single-instance,
    -- so this is harmless if D-Bus activation already started it.
    hl.exec_cmd("/usr/bin/kdeconnectd")
end)
