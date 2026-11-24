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
