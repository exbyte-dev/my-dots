-- [rice-recovery] Keep KWallet as the only secret store, same as in Plasma.
-- ii's own gnome-keyring line in hyprland/execs.lua is commented out;
-- ~/.local/share/ii-overlay/post-update.sh re-does that after ii updates.
hl.on("hyprland.start", function ()
    -- Open the wallet with the login password that pam_kwallet5 handed over.
    hl.exec_cmd("/usr/lib/pam_kwallet_init")
    -- Serve org.freedesktop.secrets (Zen, Bitwarden, gh, ...) from KWallet.
    hl.exec_cmd("/usr/bin/ksecretd")

    -- Random wallpaper from ~/Pictures/Wallpapers at login, then every 30 minutes.
    hl.exec_cmd("$HOME/.local/share/ii-overlay/wallpaper-rotate.sh --loop")
end)
