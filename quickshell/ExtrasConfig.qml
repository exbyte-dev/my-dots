import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// [rice-recovery] Settings > Extras: the additions made on top of ii.
// Values live in ~/.config/illogical-impulse/overlay.json (OverlaySettings).
// Source of truth: ~/.local/share/ii-overlay/quickshell/ExtrasConfig.qml
ContentPage {
    forceWidth: true

    ContentSection {
        icon: "graphic_eq"
        title: Translation.tr("Audio visualizer")

        ConfigSwitch {
            buttonIcon: "graphic_eq"
            text: Translation.tr("Show bars along the bottom of the screen (Super+Alt+V)")
            checked: OverlaySettings.options.visualizer.enable
            onCheckedChanged: OverlaySettings.options.visualizer.enable = checked
        }
        ConfigSwitch {
            buttonIcon: "desktop_windows"
            text: Translation.tr("Only on empty workspaces (stops completely otherwise)")
            checked: OverlaySettings.options.visualizer.emptyWorkspacesOnly
            onCheckedChanged: OverlaySettings.options.visualizer.emptyWorkspacesOnly = checked
        }
        ContentSubsection {
            title: Translation.tr("On battery")
            ConfigSelectionArray {
                currentValue: OverlaySettings.options.visualizer.onBattery
                onSelected: newValue => OverlaySettings.options.visualizer.onBattery = newValue
                options: [
                    { displayName: Translation.tr("Off"), icon: "battery_saver", value: 0 },
                    { displayName: Translation.tr("30 fps"), icon: "speed", value: 1 },
                    { displayName: Translation.tr("60 fps"), icon: "bolt", value: 2 }
                ]
            }
        }
        ConfigSpinBox {
            icon: "height"
            text: Translation.tr("Height (% of screen)")
            value: OverlaySettings.options.visualizer.heightPercent
            from: 5
            to: 50
            stepSize: 1
            onValueChanged: OverlaySettings.options.visualizer.heightPercent = value
        }
        ConfigSpinBox {
            icon: "opacity"
            text: Translation.tr("Opacity (%)")
            value: OverlaySettings.options.visualizer.opacityPercent
            from: 10
            to: 100
            stepSize: 5
            onValueChanged: OverlaySettings.options.visualizer.opacityPercent = value
        }
        ConfigSpinBox {
            icon: "view_column"
            text: Translation.tr("Number of bars")
            value: OverlaySettings.options.visualizer.bars
            from: 8
            to: 100
            stepSize: 2
            onValueChanged: OverlaySettings.options.visualizer.bars = value
        }
    }

    ContentSection {
        icon: "wallpaper"
        title: Translation.tr("Wallpaper rotation")

        ConfigSwitch {
            buttonIcon: "shuffle"
            text: Translation.tr("Random wallpaper from ~/Pictures/Wallpapers")
            checked: OverlaySettings.options.wallpaperRotation.enable
            onCheckedChanged: OverlaySettings.options.wallpaperRotation.enable = checked
        }
        ConfigSpinBox {
            icon: "schedule"
            text: Translation.tr("Change every (minutes)")
            value: OverlaySettings.options.wallpaperRotation.intervalMinutes
            from: 1
            to: 720
            stepSize: 5
            onValueChanged: OverlaySettings.options.wallpaperRotation.intervalMinutes = value
        }
    }

    ContentSection {
        icon: "format_quote"
        title: Translation.tr("Desktop clock quote")

        ConfigSwitch {
            buttonIcon: "shuffle"
            text: Translation.tr("Random quote (list: ~/.local/share/ii-overlay/quotes/quotes.json)")
            checked: OverlaySettings.options.quotes.enable
            onCheckedChanged: OverlaySettings.options.quotes.enable = checked
        }
        ContentSubsection {
            title: Translation.tr("New quote")
            ConfigSelectionArray {
                currentValue: OverlaySettings.options.quotes.changeWith
                onSelected: newValue => OverlaySettings.options.quotes.changeWith = newValue
                options: [
                    { displayName: Translation.tr("With wallpaper"), icon: "wallpaper", value: 0 },
                    { displayName: Translation.tr("Hourly"), icon: "schedule", value: 1 },
                    { displayName: Translation.tr("Daily"), icon: "today", value: 2 }
                ]
            }
        }
        ConfigSwitch {
            buttonIcon: "menu_book"
            text: Translation.tr("Also non-anime quotes (philosophers, writers, commanders)")
            checked: OverlaySettings.options.quotes.includeOther
            onCheckedChanged: OverlaySettings.options.quotes.includeOther = checked
        }
        ConfigSwitch {
            buttonIcon: "person"
            text: Translation.tr("Show who said it")
            checked: OverlaySettings.options.quotes.showSource
            onCheckedChanged: OverlaySettings.options.quotes.showSource = checked
        }
        ConfigSpinBox {
            icon: "short_text"
            text: Translation.tr("Longest quote (characters)")
            value: OverlaySettings.options.quotes.maxLength
            from: 40
            to: 300
            stepSize: 10
            onValueChanged: OverlaySettings.options.quotes.maxLength = value
        }
    }

    ContentSection {
        icon: "network_check"
        title: Translation.tr("Bar")

        ConfigSwitch {
            buttonIcon: "swap_vert"
            text: Translation.tr("Network meter (download / upload speed)")
            checked: OverlaySettings.options.networkMeter.enable
            onCheckedChanged: OverlaySettings.options.networkMeter.enable = checked
        }

        ConfigSwitch {
            buttonIcon: "cell_tower"
            text: Translation.tr("Glo router (data balance + network mode)")
            checked: OverlaySettings.options.gloRouter.enable
            onCheckedChanged: OverlaySettings.options.gloRouter.enable = checked
        }

        ConfigSpinBox {
            enabled: OverlaySettings.options.gloRouter.enable
            icon: "data_usage"
            text: Translation.tr("Check data balance every (min)")
            value: OverlaySettings.options.gloRouter.balanceIntervalMinutes
            from: 5
            to: 360
            stepSize: 5
            onValueChanged: OverlaySettings.options.gloRouter.balanceIntervalMinutes = value
        }
    }

    ContentSection {
        id: startupSection
        icon: "rocket_launch"
        title: Translation.tr("Startup apps")

        // Copy-on-write: JsonAdapter only saves when the list is reassigned.
        function setApp(i, changes) {
            const apps = Array.from(OverlaySettings.options.autostart.apps);
            apps[i] = Object.assign({}, apps[i], changes);
            OverlaySettings.options.autostart.apps = apps;
        }
        function removeApp(i) {
            const apps = Array.from(OverlaySettings.options.autostart.apps);
            apps.splice(i, 1);
            OverlaySettings.options.autostart.apps = apps;
        }
        function addApp() {
            const apps = Array.from(OverlaySettings.options.autostart.apps);
            apps.push({ name: "", command: "", workspace: 0, enable: true });
            OverlaySettings.options.autostart.apps = apps;
        }

        StyledText {
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            text: Translation.tr("Launched at login. Workspace 0 = wherever you are; any other number opens it there in the background. Changes apply at your next login.")
        }

        Repeater {
            model: OverlaySettings.options.autostart.apps

            RowLayout {
                id: appRow
                required property var modelData
                required property int index
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                spacing: 8

                StyledSwitch {
                    checked: appRow.modelData.enable
                    onToggled: startupSection.setApp(appRow.index, { enable: checked })
                }
                MaterialTextField {
                    Layout.preferredWidth: 130
                    placeholderText: Translation.tr("Name")
                    text: appRow.modelData.name
                    onEditingFinished: if (text !== appRow.modelData.name) startupSection.setApp(appRow.index, { name: text })
                }
                MaterialTextField {
                    Layout.fillWidth: true
                    placeholderText: Translation.tr("Command")
                    text: appRow.modelData.command
                    onEditingFinished: if (text.trim() !== appRow.modelData.command) startupSection.setApp(appRow.index, { command: text.trim() })
                }
                MaterialSymbol {
                    text: "workspaces"
                    iconSize: 20
                    color: Appearance.colors.colOnSecondaryContainer
                }
                StyledSpinBox {
                    from: 0
                    to: 10
                    stepSize: 1
                    value: appRow.modelData.workspace
                    onValueChanged: if (value !== appRow.modelData.workspace) startupSection.setApp(appRow.index, { workspace: value })
                }
                IconToolbarButton {
                    text: "delete"
                    onClicked: startupSection.removeApp(appRow.index)
                }
            }
        }

        RippleButtonWithIcon {
            Layout.leftMargin: 8
            materialIcon: "add"
            mainText: Translation.tr("Add app")
            onClicked: startupSection.addApp()
        }
    }

    ContentSection {
        icon: "hearing"
        title: Translation.tr("Nearby music")

        ConfigSwitch {
            buttonIcon: "hearing"
            text: Translation.tr("Keep checking what's playing around you (shows in the bar)")
            checked: OverlaySettings.options.nearbyMusic.enable
            onCheckedChanged: OverlaySettings.options.nearbyMusic.enable = checked
        }
        ConfigSwitch {
            buttonIcon: "speaker"
            text: Translation.tr("Listen to system sound instead of the mic")
            checked: OverlaySettings.options.nearbyMusic.source === "monitor"
            onCheckedChanged: OverlaySettings.options.nearbyMusic.source = checked ? "monitor" : "input"
        }
        ConfigSpinBox {
            icon: "av_timer"
            text: Translation.tr("Rest between checks (s)")
            value: OverlaySettings.options.nearbyMusic.pauseInterval
            from: 3
            to: 300
            stepSize: 1
            onValueChanged: OverlaySettings.options.nearbyMusic.pauseInterval = value
        }
        ConfigSpinBox {
            icon: "bedtime"
            text: Translation.tr("Rest when nothing's playing (s)")
            value: OverlaySettings.options.nearbyMusic.idlePauseInterval
            from: 5
            to: 600
            stepSize: 5
            onValueChanged: OverlaySettings.options.nearbyMusic.idlePauseInterval = value
        }
        ContentSubsection {
            title: Translation.tr("On battery")
            ConfigSelectionArray {
                currentValue: OverlaySettings.options.nearbyMusic.onBattery
                onSelected: newValue => OverlaySettings.options.nearbyMusic.onBattery = newValue
                options: [
                    { displayName: Translation.tr("Keep going"), icon: "bolt", value: 0 },
                    { displayName: Translation.tr("Pause when low"), icon: "battery_3_bar", value: 1 },
                    { displayName: Translation.tr("Pause on battery"), icon: "battery_saver", value: 2 }
                ]
            }
        }
        ConfigSpinBox {
            enabled: OverlaySettings.options.nearbyMusic.onBattery === 1
            icon: "battery_alert"
            text: Translation.tr("\"Low\" means below (%)")
            value: OverlaySettings.options.nearbyMusic.batteryThreshold
            from: 5
            to: 95
            stepSize: 5
            onValueChanged: OverlaySettings.options.nearbyMusic.batteryThreshold = value
        }
    }

    ContentSection {
        icon: "lyrics"
        title: Translation.tr("Lyrics")

        ConfigSwitch {
            buttonIcon: "lyrics"
            text: Translation.tr("Synced lyrics from lrclib.net (desktop card)")
            checked: OverlaySettings.options.lyrics.enable
            onCheckedChanged: OverlaySettings.options.lyrics.enable = checked
        }
        ConfigSwitch {
            enabled: OverlaySettings.options.lyrics.enable
            buttonIcon: "subtitles"
            text: Translation.tr("Show the current line in the bar instead of the title")
            checked: OverlaySettings.options.lyrics.inBar
            onCheckedChanged: OverlaySettings.options.lyrics.inBar = checked
        }
        ConfigSpinBox {
            enabled: OverlaySettings.options.lyrics.enable
            icon: "more_time"
            text: Translation.tr("Nudge lyrics for nearby songs (s, + = later)")
            value: Math.round(OverlaySettings.options.lyrics.nearbyOffsetSeconds)
            from: -15
            to: 15
            stepSize: 1
            onValueChanged: OverlaySettings.options.lyrics.nearbyOffsetSeconds = value
        }
    }

    ContentSection {
        icon: "widgets"
        title: Translation.tr("Desktop cards")

        ConfigSwitch {
            buttonIcon: "music_note"
            text: Translation.tr("Now playing (lyrics, heard today)")
            checked: OverlaySettings.options.desktopCards.nowPlaying
            onCheckedChanged: OverlaySettings.options.desktopCards.nowPlaying = checked
        }
        ConfigSwitch {
            buttonIcon: "code"
            text: Translation.tr("GitHub (contributions, PRs, CI)")
            checked: OverlaySettings.options.desktopCards.dev
            onCheckedChanged: OverlaySettings.options.desktopCards.dev = checked
        }
        ConfigSpinBox {
            enabled: OverlaySettings.options.desktopCards.dev
            icon: "update"
            text: Translation.tr("Refresh GitHub every (min)")
            value: OverlaySettings.options.desktopCards.devRefreshMinutes
            from: 5
            to: 240
            stepSize: 5
            onValueChanged: OverlaySettings.options.desktopCards.devRefreshMinutes = value
        }
        StyledText {
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            text: Translation.tr("Drag a card to move it. They sit under your windows, like the clock.")
        }
        RippleButtonWithIcon {
            Layout.leftMargin: 8
            materialIcon: "restart_alt"
            mainText: Translation.tr("Put the cards back in their default spots")
            onClicked: {
                const c = OverlaySettings.options.desktopCards;
                c.nowPlayingX = -1; c.nowPlayingY = -1; c.devX = -1; c.devY = -1;
            }
        }
    }

    ContentSection {
        icon: "battery_charging_80"
        title: Translation.tr("Battery care")

        ConfigSwitch {
            enabled: BatteryCare.writable
            buttonIcon: "battery_charging_80"
            text: BatteryCare.writable
                ? Translation.tr("Stop charging at %1% while plugged in (now: %2)").arg(OverlaySettings.options.batteryCare.end).arg(BatteryCare.on ? Translation.tr("on, %1-%2%").arg(BatteryCare.currentStart).arg(BatteryCare.currentEnd) : BatteryCare.type)
                : Translation.tr("Needs a one-time setup: run ~/.local/share/ii-overlay/apply/battery-care.sh in a terminal")
            checked: BatteryCare.on
            onCheckedChanged: if (checked !== BatteryCare.on) BatteryCare.setOn(checked)
        }
        ConfigSpinBox {
            icon: "battery_full"
            text: Translation.tr("Stop charging at (%)")
            value: OverlaySettings.options.batteryCare.end
            from: 55
            to: 100
            stepSize: 5
            onValueChanged: {
                OverlaySettings.options.batteryCare.end = value;
                OverlaySettings.options.batteryCare.start = Math.max(50, value - 5);
            }
        }
    }

    ContentSection {
        icon: "lock"
        title: Translation.tr("Lock screen")

        ConfigSwitch {
            buttonIcon: "face"
            text: Translation.tr("Face unlock with Howdy (on lock, and Enter with an empty field)")
            checked: OverlaySettings.options.lock.faceUnlock
            onCheckedChanged: OverlaySettings.options.lock.faceUnlock = checked
        }
    }
}
