-- [rice-recovery] One cursor everywhere. ii sets Bibata for Hyprland itself (hyprland/execs.lua);
-- this covers apps that draw their own cursor (X11 apps, which otherwise fall back to Adwaita).
-- GTK and Qt get it from KDE's setting (kcminputrc), which kded6 syncs to GTK.
hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")
hl.env("XCURSOR_SIZE", "24")
