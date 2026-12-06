// [rice-recovery] bar redesign v1
// Floating "islands" (same height, fully rounded, one colour), clock + date in the
// exact centre of the bar, no window title.
//   [claude][workspaces][load | net][media]     [clock • date]     [glo][utils | battery][tray][mic/cam][status]
// The Claude button (ClaudeCodeButton.qml) replaces ii's Gemini sidebar button; clicking empty space
// on the left opens its menu too. ii's left sidebar still opens with its keybind.
// Source of truth: ~/.local/share/ii-overlay/quickshell/OverlayBarContent.qml
// (installed by ~/.local/share/ii-overlay/apply/bar-layout.sh, which points Bar.qml at it;
// ii's own BarContent.qml is left alone).
import qs.modules.ii.bar.weather
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Item { // Bar content region
    id: root

    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)
    property real useShortenedForm: (Appearance.sizes.barHellaShortenScreenWidthThreshold >= screen?.width) ? 2 : (Appearance.sizes.barShortenScreenWidthThreshold >= screen?.width) ? 1 : 0

    // Look: every island shares these
    readonly property real islandHeight: Appearance.sizes.baseBarHeight - 8
    readonly property real islandGap: 6
    readonly property real edgeMargin: 16 // leaves room for the scroll hints at the screen edges
    readonly property color islandColor: ColorUtils.transparentize(Appearance.colors.colLayer0Base, 0.2)
    readonly property color islandBorder: ColorUtils.transparentize(Appearance.m3colors.m3outlineVariant, 0.6)
    readonly property color islandHover: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.9)
    readonly property color islandPress: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.8)
    readonly property color dividerColor: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.82)

    component Island: Rectangle {
        id: island
        default property alias content: islandRow.data
        property real padding: 10
        property alias spacing: islandRow.spacing
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: islandRow.implicitWidth + padding * 2
        implicitHeight: root.islandHeight
        radius: height / 2
        color: root.islandColor
        border.width: 1
        border.color: root.islandBorder

        RowLayout {
            // Natural height, centred: most bar widgets are bar-height (40) and a
            // layout pins items taller than itself to its top edge.
            id: islandRow
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: island.padding
                rightMargin: island.padding
            }
            spacing: 8
        }
    }

    component Divider: Rectangle {
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: 1
        implicitHeight: Math.round(root.islandHeight * 0.45)
        color: root.dividerColor
    }

    // Background (only when Settings > Bar > background is on; off in this rice)
    Loader {
        active: Config.options.bar.showBackground && Config.options.bar.cornerStyle === 1 && Config.options.bar.floatStyleShadow
        anchors.fill: barBackground
        sourceComponent: StyledRectangularShadow {
            anchors.fill: undefined
            target: barBackground
        }
    }
    Rectangle {
        id: barBackground
        anchors {
            fill: parent
            margins: Config.options.bar.cornerStyle === 1 ? (Appearance.sizes.hyprlandGapsOut) : 0
        }
        color: Config.options.bar.showBackground ? Appearance.colors.colLayer0 : "transparent"
        radius: Config.options.bar.cornerStyle === 1 ? Appearance.rounding.windowRounding : 0
        border.width: Config.options.bar.cornerStyle === 1 ? 1 : 0
        border.color: Appearance.colors.colLayer0Border
    }

    // ── Centre: clock + date, always at the exact middle ─────────────────────
    Island {
        id: clockIsland
        anchors.centerIn: parent
        padding: 14

        ClockWidget {
            showDate: (Config.options.bar.verbose && root.useShortenedForm < 2)
            Layout.alignment: Qt.AlignVCenter
        }
    }

    // ── Left: Claude, workspaces, load, media | scroll = brightness, click = Claude menu ──
    FocusedScrollMouseArea {
        id: barLeftSideMouseArea
        anchors {
            top: parent.top
            bottom: parent.bottom
            left: parent.left
            right: clockIsland.left
            rightMargin: root.islandGap
        }
        implicitWidth: leftRow.implicitWidth
        implicitHeight: Appearance.sizes.baseBarHeight

        onScrollDown: Brightness.decreaseBrightness()
        onScrollUp: Brightness.increaseBrightness()
        onMovedAway: GlobalStates.osdBrightnessOpen = false
        onPressed: event => {
            if (event.button === Qt.LeftButton)
                claudeButton.toggleMenu();
        }

        ScrollHint {
            reveal: barLeftSideMouseArea.hovered
            icon: Hyprsunset.gamma === 100 ? "light_mode" : "wb_twilight"
            tooltipText: Translation.tr("Scroll to change brightness")
            side: "left"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
        }

        RowLayout {
            id: leftRow
            anchors {
                left: parent.left
                leftMargin: root.edgeMargin
                verticalCenter: parent.verticalCenter
            }
            width: Math.min(implicitWidth, parent.width - root.edgeMargin)
            spacing: root.islandGap

            Island { // [rice-recovery] Claude Code menu (ClaudeCodeButton.qml), in place of ii's Gemini sidebar button
                implicitWidth: root.islandHeight
                padding: 0

                ClaudeCodeButton {
                    id: claudeButton
                    Layout.alignment: Qt.AlignCenter
                    colBackground: barLeftSideMouseArea.hovered ? root.islandHover : "transparent"
                    colBackgroundHover: root.islandHover
                    colRipple: root.islandPress
                }
            }

            Island { // Workspaces | right-click = overview
                padding: 4

                Workspaces {
                    id: workspacesWidget
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            Island { // System load + network meter
                padding: 8

                // [rice-recovery] RAM and CPU only (ii's Resources adds swap whenever nothing is playing)
                Resource {
                    iconName: "memory"
                    percentage: ResourceUsage.memoryUsedPercentage
                    warningThreshold: Config.options.bar.resources.memoryWarningThreshold
                }
                Resource {
                    iconName: "planner_review"
                    percentage: ResourceUsage.cpuUsage
                    warningThreshold: Config.options.bar.resources.cpuWarningThreshold
                }

                Divider {
                    visible: netSpeed.visible
                }

                // [rice-recovery] network meter (Settings > Extras > Bar)
                NetworkSpeed {
                    id: netSpeed
                    visible: root.useShortenedForm < 2 && OverlaySettings.options.networkMeter.enable
                }
            }

            Island { // Media: only while something is loaded in a player
                // also shown for the song heard nearby (Nearby music, apply/music.sh)
                visible: root.useShortenedForm < 2 && ((MprisController.activePlayer?.trackTitle?.length ?? 0) > 0
                    || (NearbyMusic.active && NearbyMusic.hasTrack))
                // last on the left: shrinks (title elides) rather than run into the clock
                Layout.fillWidth: true
                Layout.minimumWidth: root.islandHeight * 2
                Layout.maximumWidth: 340
                padding: 3 // the art ring and the play button sit concentric with the rounded ends

                OverlayMedia { // [rice-recovery] ii's Media + nearby songs, lyrics, heard today
                    Layout.fillWidth: true
                }
            }
        }
    }

    // ── Right: glo, utils, tray, status | scroll = volume, click = right sidebar ──
    FocusedScrollMouseArea {
        id: barRightSideMouseArea
        anchors {
            top: parent.top
            bottom: parent.bottom
            left: clockIsland.right
            leftMargin: root.islandGap
            right: parent.right
        }
        implicitWidth: rightRow.implicitWidth
        implicitHeight: Appearance.sizes.baseBarHeight

        onScrollDown: Audio.decrementVolume();
        onScrollUp: Audio.incrementVolume();
        onMovedAway: GlobalStates.osdVolumeOpen = false;
        onPressed: event => {
            if (event.button === Qt.LeftButton) {
                GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
            }
        }

        ScrollHint {
            reveal: barRightSideMouseArea.hovered
            icon: "volume_up"
            tooltipText: Translation.tr("Scroll to change volume")
            side: "right"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
        }

        RowLayout {
            id: rightRow
            anchors {
                right: parent.right
                rightMargin: root.edgeMargin
                verticalCenter: parent.verticalCenter
            }
            spacing: root.islandGap

            Loader { // Weather (off unless enabled in Settings)
                Layout.alignment: Qt.AlignVCenter
                active: Config.options.bar.weather.enable
                visible: active
                sourceComponent: Island {
                    WeatherBar {}
                }
            }

            Island { // [rice-recovery] Glo router: data balance + network mode (Settings > Extras > Bar)
                visible: gloPill.item?.shown ?? false
                padding: 8

                Loader { // by file name, so the bar still loads if apply/glo.sh hasn't run
                    id: gloPill
                    Layout.alignment: Qt.AlignVCenter
                    active: root.useShortenedForm < 2 && (OverlaySettings.options.gloRouter?.enable ?? false)
                    source: "GloRouterPill.qml"
                }
            }

            Island { // Screenshot / record / mic + battery
                visible: utilButtons.visible || batteryIndicator.visible
                padding: 8

                UtilButtons {
                    id: utilButtons
                    visible: (Config.options.bar.verbose && root.useShortenedForm === 0)
                    Layout.alignment: Qt.AlignVCenter
                }

                Divider {
                    visible: utilButtons.visible && batteryIndicator.visible
                }

                BatteryIndicator {
                    id: batteryIndicator
                    visible: (root.useShortenedForm < 2 && Battery.available)
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            Island { // Tray (always shown: hiding it stops monochrome tray icons from drawing)
                visible: root.useShortenedForm === 0
                padding: 8

                SysTray {
                    id: sysTray
                    showSeparator: false
                    invertSide: Config?.options.bar.bottom
                    Layout.fillHeight: true // tray icons size themselves to this height
                }
            }

            Island { // [rice-recovery] mic / camera in use (PrivacyIndicator.qml); hover = which apps
                visible: privacyIndicator.shown
                padding: 10
                color: Appearance.colors.colPrimary
                border.color: Appearance.colors.colPrimary

                PrivacyIndicator {
                    id: privacyIndicator
                }
            }

            Island { // Status indicators | click = right sidebar
                padding: 0

                RippleButton {
                    id: rightSidebarButton

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitWidth: indicatorsRowLayout.implicitWidth + 12 * 2
                    implicitHeight: root.islandHeight

                    buttonRadius: Appearance.rounding.full
                    colBackground: barRightSideMouseArea.hovered ? root.islandHover : "transparent"
                    colBackgroundHover: root.islandHover
                    colRipple: root.islandPress
                    colBackgroundToggled: Appearance.colors.colSecondaryContainer
                    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                    colRippleToggled: Appearance.colors.colSecondaryContainerActive
                    toggled: GlobalStates.sidebarRightOpen
                    property color colText: toggled ? Appearance.m3colors.m3onSecondaryContainer : Appearance.colors.colOnLayer0

                    Behavior on colText {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }

                    onPressed: {
                        GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
                    }

                    RowLayout {
                        id: indicatorsRowLayout
                        anchors.centerIn: parent
                        property real realSpacing: 14
                        spacing: 0

                        Revealer {
                            reveal: Audio.sink?.audio?.muted ?? false
                            Layout.fillHeight: true
                            Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                            Behavior on Layout.rightMargin {
                                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                            }
                            MaterialSymbol {
                                text: "volume_off"
                                iconSize: Appearance.font.pixelSize.larger
                                color: rightSidebarButton.colText
                            }
                        }
                        Revealer {
                            reveal: Audio.source?.audio?.muted ?? false
                            Layout.fillHeight: true
                            Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                            Behavior on Layout.rightMargin {
                                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                            }
                            MaterialSymbol {
                                text: "mic_off"
                                iconSize: Appearance.font.pixelSize.larger
                                color: rightSidebarButton.colText
                            }
                        }
                        HyprlandXkbIndicator {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.rightMargin: indicatorsRowLayout.realSpacing
                            color: rightSidebarButton.colText
                        }
                        Revealer {
                            reveal: Notifications.silent || Notifications.unread > 0
                            Layout.fillHeight: true
                            Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                            implicitHeight: reveal ? notificationUnreadCount.implicitHeight : 0
                            implicitWidth: reveal ? notificationUnreadCount.implicitWidth : 0
                            Behavior on Layout.rightMargin {
                                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                            }
                            NotificationUnreadCount {
                                id: notificationUnreadCount
                            }
                        }
                        MaterialSymbol {
                            text: Network.materialSymbol
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                        }
                        MaterialSymbol {
                            Layout.leftMargin: indicatorsRowLayout.realSpacing
                            visible: BluetoothStatus.available
                            text: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                        }
                    }
                }
            }
        }
    }
}
