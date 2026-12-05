pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

// [rice-recovery] One app in the app drawer: icon over a two-line name.
// Source of truth: ~/.local/share/ii-overlay/quickshell/overlayAppDrawer/
RippleButton {
    id: tile
    property var entry: null
    property bool current: false

    padding: 8
    buttonRadius: Appearance.rounding.normal
    toggled: tile.current
    colBackgroundHover: Appearance.colors.colLayer0Hover
    colRipple: Appearance.colors.colLayer0Active
    colBackgroundToggled: Appearance.colors.colSecondaryContainer
    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
    colRippleToggled: Appearance.colors.colSecondaryContainerActive

    contentItem: Item {
        ColumnLayout {
            anchors.centerIn: parent
            width: parent.width
            spacing: 8

            IconImage {
                Layout.alignment: Qt.AlignHCenter
                implicitSize: 46
                source: Quickshell.iconPath(tile.entry?.icon ?? "", "application-x-executable")
            }

            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: tile.entry?.name ?? ""
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: tile.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer0
            }
        }
    }
}
