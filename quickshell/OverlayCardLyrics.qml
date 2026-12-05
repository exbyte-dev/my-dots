import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris

// [rice-recovery] Synced lyrics strip for ii's media card (mediaControls/PlayerControl.qml): the
// current line in the card's own colours and the next one dimmed, along the bottom of the card.
// PlayerControl loads this by file name and grows by extraHeight while it's shown (MediaControls.qml
// adds that to the card's height), so with no lyrics the card is exactly ii's.
// Source of truth: ~/.local/share/ii-overlay/quickshell/OverlayCardLyrics.qml
// (installed into ii, and PlayerControl/MediaControls patched, by ~/.local/share/ii-overlay/apply/music.sh).
Item {
    id: root
    property MprisPlayer player
    property QtObject colors // the card's blendedColors

    // Lyrics follows the active player. Match its song by title, not by player object: Spotify shows
    // up as two MPRIS players and the card can pick the other one. Other songs' cards stay as they are.
    readonly property string title: StringUtils.cleanMusicTitle(root.player?.trackTitle) || (root.player?.trackTitle ?? "")
    readonly property bool shown: Lyrics.hasSynced && Lyrics.source === "player" && title !== "" && title === Lyrics.title
    readonly property real extraHeight: shown ? column.implicitHeight + 8 : 0

    visible: shown
    implicitHeight: column.implicitHeight

    // A lyric line that fades and slides when it changes. Not StyledText's animateChange: that
    // animates the item's own y back to where it was created, which in a layout is 0, so the
    // second line ended up drawn on top of the first. A Translate leaves the layout alone.
    component LyricLine: StyledText {
        id: line
        Layout.fillWidth: true
        elide: Text.ElideRight
        transform: Translate { id: shift }

        Behavior on text {
            SequentialAnimation {
                alwaysRunToEnd: true
                ParallelAnimation {
                    NumberAnimation { target: line; property: "opacity"; to: 0; duration: 110; easing.type: Easing.InSine }
                    NumberAnimation { target: shift; property: "y"; to: -4; duration: 110; easing.type: Easing.InSine }
                }
                PropertyAction {} // the text changes here, while it's invisible
                PropertyAction { target: shift; property: "y"; value: 4 }
                ParallelAnimation {
                    NumberAnimation { target: line; property: "opacity"; to: 1; duration: 160; easing.type: Easing.OutSine }
                    NumberAnimation { target: shift; property: "y"; to: 0; duration: 160; easing.type: Easing.OutSine }
                }
            }
        }
    }

    ColumnLayout {
        id: column
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        spacing: 1

        LyricLine { // the line being sung
            text: Lyrics.currentLine || "♪"
            font.pixelSize: Appearance.font.pixelSize.normal
            font.weight: Font.DemiBold
            color: root.colors?.colOnLayer0 ?? Appearance.colors.colOnLayer0
        }
        LyricLine { // what comes next
            text: Lyrics.nextLine || " "
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: root.colors?.colSubtext ?? Appearance.colors.colSubtext
        }
    }
}
