import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs
import qs.modules.common.functions

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Hyprland

// [rice-recovery] ii's bar media pill (Media.qml), reworked:
//  - album art in a progress ring (dimmed while paused); title with the artist dimmed beside it
//  - previous / play-pause / next slide in at the right end on hover
//  - left click opens ii's media card, middle = play/pause, right/forward = next, back = previous
//  - scroll = volume of whatever is playing: the player's own MPRIS volume (so a phone playing through
//    KDE Connect gets its volume changed), else that app's PipeWire stream, else the system volume
// plus:
//  - the song heard nearby (NearbyMusic) when nothing plays on this machine; click opens it in Spotify
//  - optionally the current synced lyric line instead of the title (Lyrics, Settings > Extras)
//  - a hover popup with the nearby song and its synced lyrics, plus everything heard today behind a
//    click (folded each time the popup opens). Music playing here shows its lyrics in ii's media card
//    instead (OverlayCardLyrics.qml), so there's no popup on top of that card.
// Used by OverlayBarContent.qml. Source of truth: ~/.local/share/ii-overlay/quickshell/OverlayMedia.qml
// (installed into ii by ~/.local/share/ii-overlay/apply/music.sh).
Item {
    id: root
    readonly property MprisPlayer activePlayer: MprisController.activePlayer
    readonly property string cleanedTitle: barTitle(StringUtils.cleanMusicTitle(activePlayer?.trackTitle)) || Translation.tr("No media")
    readonly property bool playerPlaying: activePlayer?.isPlaying ?? false
    // Show the song heard nearby whenever nothing is playing on this machine
    readonly property bool showNearby: NearbyMusic.active && NearbyMusic.hasTrack && !playerPlaying
    readonly property bool popupWanted: showNearby || (NearbyMusic.enabled && NearbyMusic.today.length > 0 && !playerPlaying)
    property bool historyOpen: false // "Heard today" list, folded until clicked

    readonly property string artUrl: showNearby ? (NearbyMusic.track?.coverArt ?? "") : (activePlayer?.trackArtUrl ?? "")
    readonly property real progress: showNearby
        ? (Lyrics.source === "nearby" && Lyrics.duration > 0 ? Math.min(1, Lyrics.position / Lyrics.duration) : 0)
        : ((activePlayer?.length ?? 0) > 0 ? Math.min(1, activePlayer.position / activePlayer.length) : 0)
    readonly property bool dimmed: !showNearby && !playerPlaying // paused (or stopped) here
    readonly property bool controlsShown: pillHover.hovered && !showNearby && activePlayer !== null
    readonly property string lyricLine: Lyrics.barLine !== "" && (showNearby || playerPlaying) ? Lyrics.barLine : ""

    // ---- scroll = volume ----
    // The app's own PipeWire stream, for players whose MPRIS volume can't be set
    readonly property var playerStream: {
        const p = activePlayer;
        if (!p || (p.volumeSupported && p.canControl)) return null;
        const keys = [p.identity, p.desktopEntry, (p.dbusName ?? "").split(".")[3]]
            .filter(k => k && k.length > 2).map(k => k.toLowerCase());
        return Audio.outputAppNodes.find(node => {
            const props = node.properties ?? {};
            return [props["application.name"], props["application.process.binary"], props["application.id"], node.name]
                .filter(Boolean).map(n => n.toLowerCase())
                .some(n => keys.some(k => n.includes(k) || k.includes(n)));
        }) ?? null;
    }
    PwObjectTracker {
        objects: root.playerStream ? [root.playerStream] : []
    }
    readonly property string volumeTarget: showNearby || !activePlayer ? "system"
        : (activePlayer.volumeSupported && activePlayer.canControl) ? "player"
        : playerStream?.audio ? "stream" : "system"
    property real shownVolume: 0 // what we set last; remote players (KDE Connect) answer late
    property real wheelAccum: 0
    readonly property bool showVolume: volumeFlash.running
    // "did the player move?" check: a phone has ~15 volume steps, so a 5% nudge can round back to where it was
    property real checkFrom: 0
    property int checkDir: 0
    property int checkTries: 0

    function nudgeVolume(steps) {
        if (volumeTarget === "system") {
            for (let i = 0; i < Math.abs(steps); i++) steps > 0 ? Audio.incrementVolume() : Audio.decrementVolume();
            return;
        }
        const dir = Math.sign(steps);
        if (volumeTarget === "player" && (!volumeCheck.running || dir !== checkDir)) {
            checkFrom = activePlayer.volume;
            checkDir = dir;
            checkTries = 0;
        }
        const current = showVolume ? shownVolume
            : volumeTarget === "player" ? activePlayer.volume : playerStream.audio.volume;
        setVolume(current + steps * 0.05);
        if (volumeTarget === "player") volumeCheck.restart();
    }
    function setVolume(value) {
        const next = Math.max(0, Math.min(1, Math.round(value / 0.05) * 0.05));
        if (volumeTarget === "player") activePlayer.volume = next;
        else playerStream.audio.volume = next;
        shownVolume = next;
        volumeFlash.restart();
    }
    Timer {
        id: volumeFlash // how long the pill shows the volume after a scroll
        interval: 1400
    }
    Timer {
        id: volumeCheck
        interval: 700
        onTriggered: {
            if (root.volumeTarget !== "player") return;
            const now = root.activePlayer.volume;
            const stuck = Math.abs(now - root.checkFrom) < 0.005
                && (root.checkDir > 0 ? now < 0.995 : now > 0.005);
            if (stuck && root.checkTries < 3) { // rounded back: one more step the same way
                root.checkTries++;
                root.setVolume(root.shownVolume + root.checkDir * 0.05);
                volumeCheck.restart();
            } else if (volumeFlash.running) {
                root.shownVolume = now; // show where the player actually landed
            }
        }
    }

    Layout.fillHeight: true
    implicitWidth: rowLayout.implicitWidth
    implicitHeight: Appearance.sizes.barHeight

    // Drops edition / upload noise the bar has no room for: "- Extended Version", "- Remastered 2011",
    // "(Official Video)", "[Lyrics]". Remixes and other brackets ("Swimming Pools (Drank)") stay.
    function barTitle(title) {
        const noise = /^((\d{4} )?remaster(ed)?( \d{4})?( version)?|.*\b(version|edit|mix)\b|official\b.*|.*\blyrics?\b.*|.*\bvisuali[sz]er|(hd|hq|4k|audio|explicit|clean|mv))$/i;
        const isNoise = part => noise.test(part.trim()) && !/remix/i.test(part);
        let t = title ?? "";
        t = t.replace(/\s*[\(\[]([^\)\]]*)[\)\]]/g, (m, part) => isNoise(part) ? "" : m);
        t = t.replace(/\s+[-–—]\s+([^-–—]+)$/, (m, part) => isNoise(part) ? "" : m);
        return t.trim() || (title ?? "");
    }

    function esc(text) {
        return (text ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    HoverHandler { // passive, so it still sees the cursor over the buttons
        id: pillHover
    }

    Timer { // MPRIS position isn't pushed; poll it while playing
        running: root.playerPlaying && !root.showNearby
        interval: 1000
        repeat: true
        onTriggered: root.activePlayer?.positionChanged()
    }

    MouseArea {
        id: mediaMouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.MiddleButton | Qt.BackButton | Qt.ForwardButton | Qt.RightButton | Qt.LeftButton
        onWheel: (wheel) => { // handled here, so it doesn't reach the bar's brightness scroll
            root.wheelAccum += wheel.angleDelta.y;
            const steps = Math.trunc(root.wheelAccum / 120); // touchpads send small deltas
            if (steps === 0) return;
            root.wheelAccum -= steps * 120;
            root.nudgeVolume(steps);
        }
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
    }

    RowLayout { // Real content
        id: rowLayout
        spacing: 0
        anchors.fill: parent

        Item { // album art inside the progress ring
            id: artRing
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 26
            implicitHeight: 26
            readonly property real r: width / 2

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath { // track
                    strokeColor: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.85)
                    strokeWidth: 2
                    fillColor: "transparent"
                    PathAngleArc {
                        centerX: artRing.r
                        centerY: artRing.r
                        radiusX: artRing.r - 1
                        radiusY: artRing.r - 1
                        startAngle: 0
                        sweepAngle: 360
                    }
                }
                ShapePath { // progress
                    strokeColor: root.dimmed && !root.showVolume ? Appearance.colors.colSubtext : Appearance.colors.colPrimary
                    strokeWidth: 2
                    capStyle: (root.showVolume ? root.shownVolume : root.progress) > 0 ? ShapePath.RoundCap : ShapePath.FlatCap
                    fillColor: "transparent"
                    PathAngleArc {
                        centerX: artRing.r
                        centerY: artRing.r
                        radiusX: artRing.r - 1
                        radiusY: artRing.r - 1
                        startAngle: -90
                        sweepAngle: 360 * (root.showVolume ? root.shownVolume : root.progress)
                    }
                }
            }

            Rectangle { // the disc: the art, or a note while there's none
                id: artDisc
                anchors.centerIn: parent
                width: 20
                height: 20
                radius: width / 2
                color: Appearance.colors.colSecondaryContainer
                opacity: root.dimmed ? 0.45 : 1
                Behavior on opacity {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: artImage.status !== Image.Ready
                    fill: 1
                    text: root.showNearby ? "graphic_eq" : "music_note"
                    iconSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colOnSecondaryContainer
                }

                Image {
                    id: artImage
                    anchors.fill: parent
                    visible: status === Image.Ready
                    source: root.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    sourceSize.width: 64
                    sourceSize.height: 64
                    layer.enabled: true
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: artDisc.width
                            height: artDisc.height
                            radius: artDisc.radius
                        }
                    }
                }
            }
        }

        MaterialSymbol { // heard nearby, not playing here
            visible: root.showNearby
            Layout.alignment: Qt.AlignVCenter
            Layout.leftMargin: 6
            fill: 1
            text: "hearing"
            iconSize: Appearance.font.pixelSize.normal
            color: Appearance.colors.colSubtext
        }

        Item { // the title; the volume is drawn over it while scrolling, so the pill keeps its width
            visible: Config.options.bar.verbose
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true // takes the room left; elides when the island hits its max width
            Layout.leftMargin: root.showNearby ? 4 : 7
            Layout.rightMargin: controls.visible ? 4 : 11
            implicitWidth: label.implicitWidth
            implicitHeight: label.implicitHeight

            StyledText {
                id: label
                anchors.fill: parent
                elide: Text.ElideRight
                textFormat: Text.StyledText
                color: Appearance.colors.colOnLayer1
                opacity: root.showVolume ? 0 : root.dimmed ? 0.6 : 1
                Behavior on opacity {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
                readonly property string title: root.showNearby ? (NearbyMusic.track?.title ?? "") : root.cleanedTitle
                readonly property string artist: root.showNearby ? (NearbyMusic.track?.artist ?? "") : (root.activePlayer?.trackArtist ?? "")
                text: root.lyricLine !== "" ? root.esc(root.lyricLine)
                    : root.esc(title) + (artist ? `<font color="${Appearance.colors.colSubtext}">  ${root.esc(artist)}</font>` : "")

                // quick fade whenever the line changes (new song, next lyric)
                onTextChanged: textFade.restart()
                NumberAnimation {
                    id: textFade
                    target: label
                    property: "scale"
                    from: 0.96
                    to: 1
                    duration: 180
                    easing.type: Easing.OutCubic
                }
            }

            RowLayout { // volume readout
                anchors.fill: parent
                spacing: 4
                opacity: root.showVolume ? 1 : 0
                visible: opacity > 0
                Behavior on opacity {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
                MaterialSymbol {
                    fill: 1
                    text: root.shownVolume === 0 ? "volume_off" : root.shownVolume < 0.5 ? "volume_down" : "volume_up"
                    iconSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    text: `${Math.round(root.shownVolume * 100)}%`
                    font.features: { "tnum": 1 }
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.activePlayer?.identity ?? ""
                    color: Appearance.colors.colSubtext
                }
            }
        }

        Item { // previous / play-pause / next, revealed on hover
            id: controls
            Layout.alignment: Qt.AlignVCenter
            implicitHeight: 26
            implicitWidth: root.controlsShown ? controlsRow.implicitWidth : 0
            visible: implicitWidth > 0
            clip: true
            Behavior on implicitWidth {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }

            RowLayout {
                id: controlsRow
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                opacity: root.controlsShown ? 1 : 0
                Behavior on opacity {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }

                Repeater {
                    model: ["skip_previous", "skip_next", "play_pause"]
                    delegate: RippleButton {
                        id: controlButton
                        required property string modelData
                        readonly property bool primary: modelData === "play_pause"
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: primary ? 26 : 24
                        implicitHeight: implicitWidth
                        buttonRadius: implicitWidth / 2
                        colBackground: primary ? Appearance.colors.colPrimary : "transparent"
                        colBackgroundHover: primary ? Appearance.colors.colPrimaryHover : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.88)
                        colRipple: primary ? Appearance.colors.colPrimaryActive : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.78)
                        enabled: modelData === "skip_previous" ? (root.activePlayer?.canGoPrevious ?? false)
                            : modelData === "skip_next" ? (root.activePlayer?.canGoNext ?? false)
                            : (root.activePlayer?.canTogglePlaying ?? false)
                        opacity: enabled ? 1 : 0.4
                        onClicked: {
                            if (modelData === "skip_previous") root.activePlayer?.previous();
                            else if (modelData === "skip_next") root.activePlayer?.next();
                            else root.activePlayer?.togglePlaying();
                        }

                        contentItem: MaterialSymbol {
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            fill: 1
                            text: !controlButton.primary ? controlButton.modelData : root.playerPlaying ? "pause" : "play_arrow"
                            iconSize: controlButton.primary ? Appearance.font.pixelSize.large : Appearance.font.pixelSize.larger
                            color: controlButton.primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                        }
                    }
                }
            }
        }
    }

    // ---- hover popup: nearby song + heard today ----
    property bool popupHovered: false
    Connections {
        target: pillHover
        function onHoveredChanged() { if (!pillHover.hovered) closeGrace.restart() }
    }
    onPopupHoveredChanged: if (!popupHovered) closeGrace.restart()
    Timer {
        id: closeGrace
        interval: 350
    }
    Item {
        id: hoverProxy
        anchors.fill: parent
        readonly property bool containsMouse: root.popupWanted && (pillHover.hovered || root.popupHovered || closeGrace.running)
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
