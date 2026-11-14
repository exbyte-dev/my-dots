hl.bind("CTRL+SUPER+ALT+Slash", hl.dsp.exec_cmd("xdg-open ~/.config/hypr/custom/keybinds.lua"), {description = "Edit user keybinds"} )

-- [rice-recovery] Same as Plasma: Super+Alt+K switches keyboard layout (us <-> gb).
hl.bind("SUPER + ALT + K", hl.dsp.exec_cmd("hyprctl switchxkblayout all next"), { description = "Input: Next keyboard layout" })
