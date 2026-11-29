import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs
import qs.modules.common.functions

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import Quickshell.Hyprland

// [rice-recovery] ii's bar media pill (Media.qml) plus:
//  - the song heard nearby (NearbyMusic) when nothing plays on this machine; click opens it in Spotify
//  - optionally the current synced lyric line instead of the title (Lyrics, Settings > Extras)
//  - a hover popup with the nearby song and its synced lyrics, plus everything heard today behind a
//    click (folded each time the popup opens). Music playing here shows its lyrics in ii's media card
//    instead (OverlayCardLyrics.qml), so there's no popup on top of that card.
// Used by OverlayBarContent.qml. Source of truth: ~/.local/share/ii-overlay/quickshell/OverlayMedia.qml
// (installed into ii by ~/.local/share/ii-overlay/apply-music.sh).
Item {
    id: root
    property bool borderless: Config.options.bar.borderless
    readonly property MprisPlayer activePlayer: MprisController.activePlayer
    readonly property string cleanedTitle: StringUtils.cleanMusicTitle(activePlayer?.trackTitle) || Translation.tr("No media")
    readonly property bool playerPlaying: activePlayer?.isPlaying ?? false
    // Show the song heard nearby whenever nothing is playing on this machine
    readonly property bool showNearby: NearbyMusic.active && NearbyMusic.hasTrack && !playerPlaying
    readonly property bool popupWanted: showNearby || (NearbyMusic.enabled && NearbyMusic.today.length > 0 && !playerPlaying)
    property bool historyOpen: false // "Heard today" list, folded until clicked

    Layout.fillHeight: true
    implicitWidth: rowLayout.implicitWidth + rowLayout.spacing * 2
    implicitHeight: Appearance.sizes.barHeight

    Timer {
        running: activePlayer?.playbackState == MprisPlaybackState.Playing
        interval: Config.options.resources.updateInterval
        repeat: true
        onTriggered: activePlayer.positionChanged()
    }

    MouseArea {
        id: mediaMouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.MiddleButton | Qt.BackButton | Qt.ForwardButton | Qt.RightButton | Qt.LeftButton
        onPressed: (event) => {
            if (event.button === Qt.MiddleButton) {
                activePlayer?.togglePlaying();
            } else if (event.button === Qt.BackButton) {
                activePlayer?.previous();
            } else if (event.button === Qt.ForwardButton || event.button === Qt.RightButton) {
                activePlayer?.next();
            } else if (event.button === Qt.LeftButton) {
                if (root.showNearby) NearbyMusic.openTrack();
                else GlobalStates.mediaControlsOpen = !GlobalStates.mediaControlsOpen
            }
        }
        onContainsMouseChanged: if (!containsMouse) closeGrace.restart()
    }

    RowLayout { // Real content
        id: rowLayout

        spacing: 4
        anchors.fill: parent

        ClippedFilledCircularProgress {
            id: mediaCircProg
            Layout.alignment: Qt.AlignVCenter
            lineWidth: Appearance.rounding.unsharpen
            value: root.showNearby ? (Lyrics.source === "nearby" && Lyrics.duration > 0 ? Math.min(1, Lyrics.position / Lyrics.duration) : 0)
                : activePlayer?.position / activePlayer?.length
            implicitSize: 20
            colPrimary: Appearance.colors.colOnSecondaryContainer
            enableAnimation: false

            Item {
                anchors.centerIn: parent
                width: mediaCircProg.implicitSize
                height: mediaCircProg.implicitSize

                MaterialSymbol {
                    anchors.centerIn: parent
                    fill: 1
                    text: activePlayer?.isPlaying ? "pause"
                        : root.showNearby ? "graphic_eq"
                        : NearbyMusic.active ? "hearing"
                        : "music_note"
                    iconSize: Appearance.font.pixelSize.normal
                    color: Appearance.m3colors.m3onSecondaryContainer
                }
            }
        }

        StyledText {
            visible: Config.options.bar.verbose
            width: rowLayout.width - (CircularProgress.size + rowLayout.spacing * 2)
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true // Ensures the text takes up available space
            Layout.rightMargin: rowLayout.spacing
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight // Truncates the text on the right
            color: Appearance.colors.colOnLayer1
            text: Lyrics.barLine !== "" && (root.showNearby || root.playerPlaying) ? Lyrics.barLine
                : root.showNearby ? NearbyMusic.trackText
                : `${cleanedTitle}${activePlayer?.trackArtist ? ' • ' + activePlayer.trackArtist : ''}`
        }
    }

    // ---- hover popup: nearby song + heard today ----
    property bool popupHovered: false
    onPopupHoveredChanged: if (!popupHovered) closeGrace.restart()
    Timer {
        id: closeGrace
        interval: 350
    }
    Item {
        id: hoverProxy
        anchors.fill: parent
        readonly property bool containsMouse: root.popupWanted && (mediaMouseArea.containsMouse || root.popupHovered || closeGrace.running)
        onContainsMouseChanged: if (!containsMouse) root.historyOpen = false
    }

    StyledPopup {
        hoverTarget: hoverProxy

        Item {
            anchors.centerIn: parent
            implicitWidth: popupColumn.implicitWidth
            implicitHeight: popupColumn.implicitHeight

            HoverHandler {
                id: popupHover
                onHoveredChanged: root.popupHovered = popupHover.hovered || popupMargin.containsMouse
            }
            MouseArea { // count the popup's padding too
                id: popupMargin
                z: -1
                anchors.fill: parent
                anchors.margins: -10
                hoverEnabled: true
                acceptedButtons: Qt.NoButton
                onContainsMouseChanged: root.popupHovered = popupHover.hovered || popupMargin.containsMouse
            }
            Component.onDestruction: root.popupHovered = false

            ColumnLayout {
                id: popupColumn
                spacing: 6
                width: 300

                RowLayout { // the song heard right now
                    visible: root.showNearby
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        implicitWidth: 56
                        implicitHeight: 56
                        radius: Appearance.rounding.small
                        color: Appearance.colors.colLayer2
                        clip: true
                        Image {
                            anchors.fill: parent
                            source: NearbyMusic.track?.coverArt ?? ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 112
                            sourceSize.height: 112
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText {
                            Layout.fillWidth: true
                            text: NearbyMusic.track?.title ?? ""
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            color: Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: NearbyMusic.track?.artist ?? ""
                            font.pixelSize: Appearance.font.pixelSize.small
                            elide: Text.ElideRight
                            color: Appearance.colors.colOnSurfaceVariant
                        }
                        StyledText {
                            text: Translation.tr("Heard %1").arg(NearbyMusic.heardAgoText())
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                }

                ColumnLayout { // synced lyrics: the current line, the next one dimmed
                    visible: Lyrics.hasSynced && root.showNearby && Lyrics.source === "nearby"
                    Layout.fillWidth: true
                    spacing: 2
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: Lyrics.currentLine || "♪"
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.italic: true
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        visible: text !== ""
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: Lyrics.nextLine
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.italic: true
                        color: Appearance.colors.colSubtext
                    }
                }

                RippleButton { // "Heard today": folded until clicked
                    visible: NearbyMusic.enabled && NearbyMusic.today.length > 0
                    Layout.fillWidth: true
                    implicitHeight: historyHeader.implicitHeight + 8
                    buttonRadius: Appearance.rounding.small
                    colBackground: "transparent"
                    onClicked: root.historyOpen = !root.historyOpen

                    contentItem: RowLayout {
                        id: historyHeader
                        spacing: 5
                        MaterialSymbol {
                            Layout.leftMargin: 2
                            text: "history"
                            iconSize: Appearance.font.pixelSize.large
                            color: Appearance.colors.colOnSurfaceVariant
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: Translation.tr("Heard today · %1").arg(NearbyMusic.today.length)
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnSurfaceVariant
                        }
                        MaterialSymbol {
                            Layout.rightMargin: 2
                            text: root.historyOpen ? "expand_less" : "expand_more"
                            iconSize: Appearance.font.pixelSize.large
                            color: Appearance.colors.colOnSurfaceVariant
                        }
                    }
                }

                Repeater {
                    model: root.historyOpen ? NearbyMusic.today.slice(0, 5) : []
                    delegate: RippleButton {
                        id: historyRow
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: historyRowContent.implicitHeight + 8
                        buttonRadius: Appearance.rounding.small
                        colBackground: "transparent"
                        onClicked: NearbyMusic.open(modelData)

                        contentItem: RowLayout {
                            id: historyRowContent
                            spacing: 8
                            StyledText {
                                Layout.leftMargin: 6
                                text: new Date(historyRow.modelData.heardAt).toLocaleTimeString(Qt.locale(), "hh:mm")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.family: Appearance.font.family.monospace
                                color: Appearance.colors.colSubtext
                            }
                            StyledText {
                                Layout.fillWidth: true
                                Layout.rightMargin: 6
                                text: `${historyRow.modelData.title} • ${historyRow.modelData.artist}`
                                font.pixelSize: Appearance.font.pixelSize.small
                                elide: Text.ElideRight
                                color: Appearance.colors.colOnLayer1
                            }
                        }
                    }
                }

                StyledText {
                    visible: root.historyOpen && NearbyMusic.today.length > 5
                    text: Translation.tr("+%1 more").arg(NearbyMusic.today.length - 5)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }
}
