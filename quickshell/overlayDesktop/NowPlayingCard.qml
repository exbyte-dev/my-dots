pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris

// [rice-recovery] Desktop now-playing card: this machine's player, or the song heard nearby, with
// synced lyrics (Lyrics.qml) and what you've heard today (NearbyMusic.qml).
// Source of truth: ~/.local/share/ii-overlay/quickshell/overlayDesktop/NowPlayingCard.qml
DesktopCard {
    id: root

    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property bool playerHasTrack: (player?.trackTitle ?? "") !== ""
    readonly property bool playerPlaying: playerHasTrack && (player?.isPlaying ?? false)
    readonly property bool nearby: !playerPlaying && NearbyMusic.active && NearbyMusic.hasTrack
    // "player" | "nearby" | "" (only the history is left to show)
    readonly property string mode: playerPlaying ? "player" : nearby ? "nearby" : playerHasTrack ? "player" : ""
    readonly property var history: NearbyMusic.enabled ? NearbyMusic.today.slice(mode === "nearby" ? 1 : 0, mode === "" ? 6 : 3) : []
    readonly property bool hasContent: mode !== "" || history.length > 0

    readonly property string title: mode === "player" ? (StringUtils.cleanMusicTitle(player.trackTitle) || player.trackTitle)
        : mode === "nearby" ? NearbyMusic.track.title : ""
    readonly property string artist: mode === "player" ? (player.trackArtist ?? "") : mode === "nearby" ? NearbyMusic.track.artist : ""
    readonly property string art: mode === "player" ? (player.trackArtUrl ?? "") : mode === "nearby" ? NearbyMusic.track.coverArt : ""
    readonly property bool lyricsHere: Lyrics.source !== "" && Lyrics.source === mode && Lyrics.title === title
    readonly property real length: mode === "player" ? (player?.length ?? 0) : (lyricsHere ? Lyrics.duration : 0)
    property real position: 0

    function fmt(seconds) {
        if (!(seconds > 0)) return "0:00";
        const s = Math.floor(seconds);
        return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
    }

    Timer { // progress
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.shown && root.mode !== ""
        onTriggered: {
            if (root.mode === "player") {
                root.player.positionChanged();
                root.position = root.player.position;
            } else if (root.mode === "nearby") {
                root.position = root.lyricsHere ? Lyrics.position : NearbyMusic.positionNow();
            }
        }
    }

    ColumnLayout {
        width: 360
        spacing: 10

        // ---- song ----
        RowLayout {
            visible: root.mode !== ""
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                implicitWidth: 76
                implicitHeight: 76
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer2
                clip: true
                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: coverImage.status !== Image.Ready
                    text: root.mode === "nearby" ? "graphic_eq" : "music_note"
                    iconSize: 32
                    color: Appearance.colors.colSubtext
                }
                Image {
                    id: coverImage
                    anchors.fill: parent
                    source: root.art
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 152
                    sourceSize.height: 152
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                StyledText {
                    text: root.mode === "nearby"
                        ? Translation.tr("Heard nearby · %1").arg(NearbyMusic.heardAgoText())
                        : (root.player?.identity ? Translation.tr("Playing on %1").arg(root.player.identity) : Translation.tr("Now playing"))
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.title
                    font.pixelSize: Appearance.font.pixelSize.huge
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.artist
                    font.pixelSize: Appearance.font.pixelSize.normal
                    elide: Text.ElideRight
                    color: Appearance.colors.colOnSurfaceVariant
                }
            }
        }

        // ---- progress + controls ----
        RowLayout {
            visible: root.mode !== ""
            Layout.fillWidth: true
            spacing: 8

            StyledText {
                text: root.fmt(root.position)
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.family: Appearance.font.family.numbers
                color: Appearance.colors.colSubtext
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 4
                radius: 2
                color: Appearance.colors.colLayer2
                Rectangle {
                    width: parent.width * (root.length > 0 ? Math.min(1, root.position / root.length) : 0)
                    height: parent.height
                    radius: 2
                    color: Appearance.colors.colPrimary
                }
            }
            StyledText {
                text: root.length > 0 ? root.fmt(root.length) : "--:--"
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.family: Appearance.font.family.numbers
                color: Appearance.colors.colSubtext
            }

            Repeater { // player controls, or "open in Spotify" for nearby songs
                model: root.mode === "player"
                    ? [{ icon: "skip_previous", action: "prev" }, { icon: root.playerPlaying ? "pause" : "play_arrow", action: "toggle" }, { icon: "skip_next", action: "next" }]
                    : [{ icon: "open_in_new", action: "open" }]
                delegate: RippleButton {
                    required property var modelData
                    implicitWidth: 30
                    implicitHeight: 30
                    buttonRadius: Appearance.rounding.full
                    onClicked: {
                        if (modelData.action === "prev") root.player?.previous();
                        else if (modelData.action === "next") root.player?.next();
                        else if (modelData.action === "toggle") root.player?.togglePlaying();
                        else NearbyMusic.openTrack();
                    }
                    contentItem: MaterialSymbol {
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: parent.modelData.icon
                        iconSize: Appearance.font.pixelSize.larger
                        fill: 1
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }
        }

        // ---- lyrics ----
        ColumnLayout {
            visible: root.mode !== "" && root.lyricsHere && (Lyrics.hasSynced || Lyrics.loading || Lyrics.instrumental)
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 4

            StyledText {
                visible: Lyrics.loading && !Lyrics.hasSynced
                text: Translation.tr("Finding lyrics…")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            StyledText {
                visible: Lyrics.instrumental && !Lyrics.hasSynced
                text: Translation.tr("♪ Instrumental")
                font.pixelSize: Appearance.font.pixelSize.normal
                color: Appearance.colors.colSubtext
            }
            StyledText {
                visible: Lyrics.hasSynced && text !== ""
                Layout.fillWidth: true
                text: Lyrics.previousLine
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
                opacity: 0.8
            }
            StyledText {
                id: currentLyric
                visible: Lyrics.hasSynced
                Layout.fillWidth: true
                text: Lyrics.index >= 0 ? Lyrics.currentLine : "♪"
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.huge
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
                onTextChanged: lyricFade.restart()
                NumberAnimation {
                    id: lyricFade
                    target: currentLyric
                    property: "opacity"
                    from: 0.25
                    to: 1
                    duration: 260
                    easing.type: Easing.OutCubic
                }
            }
            StyledText {
                visible: Lyrics.hasSynced && text !== ""
                Layout.fillWidth: true
                text: Lyrics.nextLine
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }

        // ---- heard today ----
        ColumnLayout {
            visible: root.history.length > 0
            Layout.fillWidth: true
            Layout.topMargin: root.mode !== "" ? 4 : 0
            spacing: 2

            RowLayout {
                spacing: 6
                MaterialSymbol {
                    text: "history"
                    iconSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    text: Translation.tr("Heard today")
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colSubtext
                }
            }
            Repeater {
                model: root.history
                delegate: RippleButton {
                    id: historyRow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: historyText.implicitHeight + 8
                    buttonRadius: Appearance.rounding.small
                    onClicked: NearbyMusic.open(modelData)
                    contentItem: StyledText {
                        id: historyText
                        leftPadding: 6
                        rightPadding: 6
                        text: `${new Date(historyRow.modelData.heardAt).toLocaleTimeString(Qt.locale(), "hh:mm")}   ${historyRow.modelData.title} • ${historyRow.modelData.artist}`
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }
        }
    }
}
