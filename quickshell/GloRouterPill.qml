import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

// [rice-recovery] Glo router pill for the bar: data balance and network mode.
// Click: refresh balance + status. Hover: details, "Ask Glo now" (texts INFO from the phone for a
// new balance right away) and buttons to switch the network mode.
// Hidden when the router can't be reached (e.g. on another Wi-Fi).
// Source of truth: ~/.local/share/ii-overlay/quickshell/GloRouterPill.qml
// (installed into ii by ~/.local/share/ii-overlay/apply/glo.sh; the bar loads it by file name).
// State lives in the GloRouter singleton (services/GloRouter.qml) so every screen shares one poller.
MouseArea {
    id: root
    // The bar reads `shown`, not `visible`: an item's `visible` reads false while its parent is hidden,
    // so a hidden island asking its child would never appear.
    readonly property bool shown: GloRouter.enabled && GloRouter.reachable
    visible: shown
    implicitWidth: row.implicitWidth + 8
    implicitHeight: Appearance.sizes.barHeight
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    cursorShape: Qt.PointingHandCursor
    onClicked: GloRouter.refresh()

    readonly property string signalIcon: {
        if (!GloRouter.connected) return "signal_cellular_nodata";
        const level = GloRouter.signal / Math.max(1, GloRouter.maxSignal);
        if (level > 0.7) return "signal_cellular_alt";
        if (level > 0.35) return "signal_cellular_alt_2_bar";
        return "signal_cellular_alt_1_bar";
    }

    // Keep the popup open while the pointer is on the pill or on the popup, with a short
    // grace period for crossing the gap between them.
    property bool popupHovered: false
    onContainsMouseChanged: if (!containsMouse) closeGrace.restart()
    onPopupHoveredChanged: if (!popupHovered) closeGrace.restart()
    Timer {
        id: closeGrace
        interval: 350
    }
    Item {
        id: hoverProxy
        anchors.fill: parent
        readonly property bool containsMouse: root.containsMouse || root.popupHovered || closeGrace.running
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 4

        MaterialSymbol {
            text: root.signalIcon
            iconSize: Appearance.font.pixelSize.normal
            color: Appearance.colors.colOnLayer1
        }
        StyledText {
            text: GloRouter.balanceShort
            font.pixelSize: Appearance.font.pixelSize.small
            color: GloRouter.noPlan ? Appearance.m3colors.m3error : Appearance.colors.colOnLayer1
        }
        StyledText {
            text: "·"
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }
        StyledText {
            text: GloRouter.modeShort
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
        }
        MaterialSymbol { // busy indicator while talking to the router
            visible: GloRouter.checkingBalance || GloRouter.switchingTo !== ""
            text: "progress_activity"
            iconSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
            RotationAnimation on rotation {
                running: parent.visible
                from: 0
                to: 360
                duration: 1000
                loops: Animation.Infinite
            }
        }
    }

    StyledPopup {
        hoverTarget: hoverProxy

        Item {
            id: popupContent
            anchors.centerIn: parent
            implicitWidth: column.implicitWidth
            implicitHeight: column.implicitHeight

            HoverHandler {
                id: contentHover
                onHoveredChanged: root.popupHovered = contentHover.hovered || marginArea.containsMouse
            }
            MouseArea { // also count the popup's padding as "on the popup"
                id: marginArea
                z: -1
                anchors.fill: parent
                anchors.margins: -10
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
                onContainsMouseChanged: root.popupHovered = contentHover.hovered || marginArea.containsMouse
            }
            Component.onDestruction: root.popupHovered = false

            ColumnLayout {
                id: column
                spacing: 4

                StyledPopupHeaderRow {
                    icon: "cell_tower"
                    label: GloRouter.provider ? Translation.tr("%1 router").arg(GloRouter.provider) : Translation.tr("Router")
                }

                StyledPopupValueRow {
                    icon: "data_usage"
                    label: Translation.tr("Data balance:")
                    value: GloRouter.checkingBalance && !GloRouter.balanceKnown ? Translation.tr("Checking…") : GloRouter.balanceShort
                }
                StyledPopupValueRow {
                    visible: GloRouter.expires !== ""
                    icon: "event"
                    label: Translation.tr("Expires:")
                    value: GloRouter.expires
                }
                StyledPopupValueRow {
                    icon: root.signalIcon
                    label: Translation.tr("Network:")
                    value: GloRouter.connected
                        ? `${GloRouter.network} ${GloRouter.networkLong ? "(" + GloRouter.networkLong + ")" : ""} · ${GloRouter.signal}/${GloRouter.maxSignal}`
                        : Translation.tr("Not connected")
                }
                StyledPopupValueRow {
                    visible: GloRouter.balanceAt > 0
                    icon: "schedule"
                    label: Translation.tr("Checked:")
                    value: GloRouter.checkingBalance ? Translation.tr("checking…")
                        : GloRouter.agoText(GloRouter.balanceAt)
                          + (GloRouter.balanceSource === "router" ? Translation.tr(" (router)") : "")
                }

                StyledText { // what the carrier said, only when the rows above couldn't show it
                    visible: text !== ""
                    Layout.topMargin: 2
                    Layout.maximumWidth: 300
                    wrapMode: Text.Wrap
                    text: GloRouter.balanceError || (GloRouter.balance === "" ? GloRouter.balanceText : "")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }

                RowLayout { // force a new answer from Glo (texts INFO to 312 from the phone)
                    Layout.topMargin: 4
                    spacing: 8
                    RippleButtonWithIcon {
                        materialIcon: "refresh"
                        mainText: GloRouter.askingGlo ? Translation.tr("Asking…") : Translation.tr("Ask Glo now")
                        enabled: !GloRouter.askingGlo
                        onClicked: GloRouter.forceBalance()
                    }
                    StyledText {
                        visible: text !== ""
                        Layout.maximumWidth: 200
                        wrapMode: Text.Wrap
                        text: GloRouter.askStatus
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }

                StyledText {
                    Layout.topMargin: 6
                    text: Translation.tr("Network mode")
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnSurfaceVariant
                }
                RowLayout {
                    spacing: 2
                    Repeater {
                        model: GloRouter.modes
                        delegate: SelectionGroupButton {
                            required property var modelData
                            required property int index
                            buttonText: modelData.label
                            toggled: GloRouter.switchingTo ? GloRouter.switchingTo === modelData.id : GloRouter.mode === modelData.id
                            enabled: GloRouter.switchingTo === ""
                            leftmost: index === 0
                            rightmost: index === GloRouter.modes.length - 1
                            onClicked: GloRouter.setMode(modelData.id)
                        }
                    }
                }

                StyledText {
                    visible: GloRouter.switchingTo !== ""
                    Layout.topMargin: 2
                    text: Translation.tr("Switching to %1, connection may drop briefly").arg(GloRouter.modeLabel(GloRouter.switchingTo))
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }
}
