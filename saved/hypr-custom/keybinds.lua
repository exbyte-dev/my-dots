hl.bind("CTRL+SUPER+ALT+Slash", hl.dsp.exec_cmd("xdg-open ~/.config/hypr/custom/keybinds.lua"), {description = "Edit user keybinds"} )

-- [rice-recovery] Same as Plasma: Super+Alt+K switches keyboard layout (us <-> gb).
hl.bind("SUPER + ALT + K", hl.dsp.exec_cmd("hyprctl switchxkblayout all next"), { description = "Input: Next keyboard layout" })

-- [rice-recovery] Show / hide the bottom audio visualizer.
hl.bind("SUPER + ALT + V", hl.dsp.exec_cmd("$HOME/.local/share/ii-overlay/visualizer/run.sh --toggle"), { description = "Shell: Toggle audio visualizer" })

-- PrtSc opens Flameshot like on Plasma (replaces ii's grim fullscreen-to-clipboard bind).
hl.unbind("Print")
hl.bind("Print", hl.dsp.exec_cmd("flameshot gui"), { description = "Utilities: Screenshot (Flameshot)" })

-- [rice-recovery] Floating terminal like the reference screenshot (rules in custom/rules.lua).
hl.bind("SUPER + SHIFT + Return", hl.dsp.exec_cmd("kitty --class floating-term -o font_size=9 zsh -c 'fastfetch --config neofetch; exec zsh'"), { description = "App: Floating terminal" })

-- [rice-recovery] App drawer (ii-overlay/apply-app-drawer.sh); fuzzel when the shell isn't running. Press again to close.
hl.bind("SUPER + Space", hl.dsp.exec_cmd("qs -c $qsConfig ipc call appDrawer toggle || pkill -x fuzzel || fuzzel"), { description = "Shell: App drawer" })
