import qs.modules.common
import qs.modules.common.functions
import QtQuick

// [rice-recovery] Base for the desktop cards: glassy background, drag to move (position saved as a
// fraction of the screen so it survives resolution changes), fades in and out.
// Source of truth: ~/.local/share/ii-overlay/quickshell/overlayDesktop/DesktopCard.qml
Rectangle {
    id: card
    property bool shown: true
    required property real defaultX
    required property real defaultY
    property real savedX: -1 // fraction of the parent's width, -1 = default spot
    property real savedY: -1
    property real padding: 16
    default property alias content: inner.data
    signal moved(real fractionX, real fractionY)

    readonly property real parentWidth: parent?.width ?? 0
    readonly property real parentHeight: parent?.height ?? 0
    readonly property real maxX: Math.max(0, parentWidth - width)
    readonly property real maxY: Math.max(0, parentHeight - height)

    function bindPosition() {
        card.x = Qt.binding(() => Math.min(card.maxX, Math.max(0, card.savedX >= 0 ? card.savedX * card.parentWidth : card.defaultX)));
        card.y = Qt.binding(() => Math.min(card.maxY, Math.max(0, card.savedY >= 0 ? card.savedY * card.parentHeight : card.defaultY)));
    }
    Component.onCompleted: bindPosition()

    implicitWidth: inner.implicitWidth + padding * 2
    implicitHeight: inner.implicitHeight + padding * 2
    radius: Appearance.rounding.large
    color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.12)
    border.width: 1
    border.color: Appearance.colors.colLayer0Border

    visible: opacity > 0
    opacity: shown ? 1 : 0
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    scale: dragArea.drag.active ? 1.03 : 1
    Behavior on scale {
        animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
    }

    MouseArea { // under the content: drag anywhere that isn't a button
        id: dragArea
        property bool dragged: false
        anchors.fill: parent
        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.ArrowCursor
        drag.target: card
        drag.minimumX: 0
        drag.minimumY: 0
        drag.maximumX: card.maxX
        drag.maximumY: card.maxY
        drag.threshold: 6
        drag.onActiveChanged: if (drag.active) dragged = true
        onReleased: {
            if (!dragged) return;
            dragged = false;
            card.moved(card.x / Math.max(1, card.parentWidth), card.y / Math.max(1, card.parentHeight));
            card.bindPosition();
        }
    }

    Item {
        id: inner
        x: card.padding
        y: card.padding
        implicitWidth: childrenRect.width
        implicitHeight: childrenRect.height
    }
}
