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
