-- [rice-recovery] Ported from Plasma (kxkbrc, kcminputrc, live KWin values).
-- Monitor needs nothing here: ii's default (preferred mode, scale 1) already
-- matches Plasma's eDP-1 1920x1080@60, scale 1.
hl.config({
    input = {
        -- Plasma: LayoutList=gb,us. Switch with Super+Alt+K (custom/keybinds.lua).
        kb_layout = "gb,us",

        touchpad = {
            natural_scroll = true,
            tap_to_click = true,
            tap_and_drag = true,
            disable_while_typing = true,
            -- Plasma uses button areas (bottom-right corner = right click),
            -- not ii's default two-finger click.
            clickfinger_behavior = false
        }
    }
})

-- Aula F75 Max (US ANSI) via its 2.4G receiver: always US, laptop stays gb.
-- Wired/Bluetooth modes show up under other names: check `hyprctl devices`.
for _, name in ipairs({ "2.4g-dongle", "2.4g-dongle-1", "2.4g-dongle-2", "2.4g-dongle-3" }) do
    hl.device({ name = name, kb_layout = "us" })
end

-- [rice-recovery] Focused window: 2 px gradient border in the wallpaper's colours
-- (primary -> tertiary from ii's generated colors.json). Each wallpaper change rewrites
-- hyprland/colors.lua, Hyprland reloads its config, and this block reads the new colours.
-- The gradient sweeps once around a window when it gains focus ("once"): it doesn't
-- redraw constantly, so it costs no battery. For a constant spin: style = "loop".
do
    local f = io.open(HOME .. "/.local/state/quickshell/user/generated/colors.json", "r")
    if f then
        local json = f:read("*a")
        f:close()
        local function colour(name)
            return json:match('"' .. name .. '"%s*:%s*"#(%x%x%x%x%x%x)"')
        end
        local a, b = colour("primary"), colour("tertiary")
        if a and b then
            hl.config({
                general = {
                    border_size = 2,
                    col = { active_border = { colors = { "rgba(" .. a .. "ee)", "rgba(" .. b .. "ee)" }, angle = 45 } },
                },
            })
        end
    end
end
hl.animation({ leaf = "borderangle", enabled = true, speed = 8, bezier = "emphasizedDecel", style = "once" })
