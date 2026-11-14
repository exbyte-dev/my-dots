hl.bind("CTRL+SUPER+ALT+Slash", hl.dsp.exec_cmd("xdg-open ~/.config/hypr/custom/keybinds.lua"), {description = "Edit user keybinds"} )

-- [rice-recovery] Same as Plasma: Super+Alt+K switches keyboard layout (us <-> gb).
hl.bind("SUPER + ALT + K", hl.dsp.exec_cmd("hyprctl switchxkblayout all next"), { description = "Input: Next keyboard layout" })

-- [rice-recovery] Floating terminal like the reference screenshot (rules in custom/rules.lua).
hl.bind("SUPER + SHIFT + Return", hl.dsp.exec_cmd("kitty --class floating-term -o font_size=9 zsh -c 'fastfetch --config neofetch; exec zsh'"), { description = "App: Floating terminal" })
