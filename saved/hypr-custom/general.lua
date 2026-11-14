-- [rice-recovery] Ported from Plasma (kxkbrc, kcminputrc, live KWin values).
-- Monitor needs nothing here: ii's default (preferred mode, scale 1) already
-- matches Plasma's eDP-1 1920x1080@60, scale 1.
hl.config({
    input = {
        -- Plasma: LayoutList=us,gb. Switch with Super+Alt+K (custom/keybinds.lua).
        kb_layout = "us,gb",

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
