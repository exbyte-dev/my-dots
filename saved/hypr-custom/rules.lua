-- [rice-recovery] Floating terminal (Super+Shift+Return, kitty --class floating-term):
-- 41% x 41% of the screen, top right, just under the bar, with the same 5 px
-- outer gap as tiled windows. 45 = the bar's 40 px reserved area + 5 px gap
-- (hyprctl monitors -j: "reserved": [0,40,0,0]; general.lua: gaps_out = 5).
hl.window_rule({match = {class = "^(floating-term)$"}, float = true})
hl.window_rule({match = {class = "^(floating-term)$"}, size = {"(monitor_w*0.41)", "(monitor_h*0.41)"}})
hl.window_rule({match = {class = "^(floating-term)$"}, move = {"(monitor_w-window_w-5)", "(45)"}})
