# my-dots

My personal layer on top of [end-4's illogical-impulse](https://github.com/end-4/dots-hyprland)
(Hyprland + Quickshell). ii itself stays stock: everything here is either a new Quickshell
module or a small patch to ii's QML marked `[rice-recovery]`, installed by an idempotent
`apply/*.sh` script. `post-update.sh` puts all of it back after ii's `./setup install`
overwrites things.

## What's in it

| Feature | Script |
| --- | --- |
| **App drawer** on Super+Space: search (names, descriptions, keywords), category chips with counts, "Frequently used", icon grid, keyboard navigation | `apply/app-drawer.sh` |
| **Redesigned bar**: floating pill islands, clock centred, workspaces + system load on the left, no window title, a **Claude Code menu** (new session, resume recent sessions, open in a recent project) in place of the Gemini button | `apply/bar-layout.sh` |
| **Network meter** in the bar, and a RAM + CPU meter (no swap) | `apply/netspeed.sh`, `apply/bar-layout.sh` |
| **Mic / camera in use** indicator in the bar (hover: which apps) | `apply/bar-layout.sh` |
| **Nearby music** (continuous song recognition), **synced lyrics**, media pill (album art in a progress ring, prev/play/next on hover, scroll = that player's own volume, KDE Connect phones included) with "heard today" | `apply/music.sh` |
| **Desktop cards**: now playing + lyrics, GitHub dev stats | `apply/desktop.sh` |
| **Battery care** toggle (stop charging at 80%) and mouse/keyboard batteries in the battery popup | `apply/battery.sh`, `apply/battery-care.sh` |
| **Sidebar audio sliders**: switch output/input device, per-app volume | `apply/audio.sh` |
| **Settings > Extras** page for all of the above | `apply/settings.sh` |
| **Howdy face unlock** on ii's lock screen (Enter on an empty password field) | `apply/howdy-lock.sh` |
| **Clock quotes** with the source on hover, **wallpaper rotation** | `apply/quote-hover.sh`, `bin/quote.sh`, `bin/wallpaper-rotate.sh` |
| **Audio visualizer** along the bottom of empty workspaces | `visualizer/run.sh` |
| **Launcher look**: fuzzel themed from the wallpaper | `apply/launcher-look.sh` |
| **Terminal look**: starship prompt, fastfetch layout, translucent kitty | `apply/terminal-look.sh` |
| Login screen background and boot splash recoloured from the wallpaper | `bin/login-background.sh`, `bin/plymouth-accent.sh` |
| **Glo router pill**: data balance and network mode (only useful with a Glo B311 router, see below) | `apply/glo.sh` |

Every `apply/*.sh` can run again safely and takes `--remove` to undo itself.

## Layout

```
post-update.sh      re-apply everything after an ii update; --check only reports
save.sh             snapshot my personal config into saved/ (see "Saving config")
apply/              one installer per feature (into ~/.config/quickshell/ii or the config it owns)
bin/                scripts that run on their own: autostart, wallpaper rotation, quotes,
                    login background, boot splash colours
quickshell/         QML modules and services copied into ii
saved/              snapshot of my personal config (see "Saving config")
launcher/ terminal/ config files installed by their apply scripts
music/ glo/ dev/    helper scripts the QML calls (Python, mostly)
battery/ visualizer/ lib/ quotes/
```

## Install

Needs a working ii install first. The scripts expect this repo at `~/.local/share/ii-overlay`.

```sh
git clone https://github.com/exbyte-dev/my-dots ~/.local/share/ii-overlay
cd ~/.local/share/ii-overlay
./post-update.sh --check   # what would change
./post-update.sh           # apply everything
```

Or pick features one at a time, e.g. `./apply/app-drawer.sh`. Some depend on others:
`apply/settings.sh` comes first for anything with a setting, and the desktop cards need
`apply/music.sh`. Quickshell hot-reloads the QML, so most changes show up straight away.

Optional tools per feature: `songrec` (nearby music), `cava` (visualizer), `gh` (dev card),
`howdy` (face unlock), `fuzzel`, `starship` and `fastfetch`, KDE Connect with a paired phone
(Glo balance), and [glorouter](https://github.com/exbyte-dev/glorouter) (Glo pill).

`post-update.sh` writes a log to `~/rice-recovery/logs/` and mentions `~/rice-recovery/RECOVERY.md`,
my local recovery notes, which aren't part of this repo.

## Updating ii

```sh
cd ~/.cache/dots-hyprland && git pull && ./setup install
~/.local/share/ii-overlay/post-update.sh
```

## Saving config

`./save.sh "message"` snapshots `~/.config/hypr/custom/`, `~/.config/hypr/hypridle.conf`,
ii's `config.json` and `overlay.json` (Settings > Extras) into `saved/` and commits. To restore
them on a new machine, copy them back:

```sh
cp -r saved/hypr-custom/. ~/.config/hypr/custom/
cp saved/hypr/hypridle.conf ~/.config/hypr/
cp saved/illogical-impulse/*.json ~/.config/illogical-impulse/
```

## Personal bits

The Glo router pill talks to a Glo (Nigeria) B311 router through glorouter, and reads the data
balance by texting the network from my phone over KDE Connect. Howdy, the hypridle steps and
the startup apps are tuned to my laptop. They're all optional: skip their apply scripts.

## License

GPL-3.0, same as ii: several files here are modified copies of ii's QML.
