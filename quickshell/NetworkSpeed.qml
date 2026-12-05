import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// [rice-recovery] Network meter for the ii bar: download and upload speed.
// Counts physical interfaces only (wl*, en*, eth*, ww*), so VPN tunnels
// (Windscribe) don't double the numbers. Reads /proc/net/dev every 2 s.
// Source of truth: ~/.local/share/ii-overlay/quickshell/NetworkSpeed.qml
// (installed into ii by ~/.local/share/ii-overlay/apply/netspeed.sh).
Item {
    id: root
    property int updateInterval: 2000
    property real rxRate: 0 // bytes per second
    property real txRate: 0
    property var previous: null

    implicitWidth: row.implicitWidth
    implicitHeight: Appearance.sizes.barHeight

    function human(bytesPerSecond) {
        if (bytesPerSecond >= 1048576)
            return (bytesPerSecond / 1048576).toFixed(bytesPerSecond >= 10485760 ? 0 : 1) + "M";
        if (bytesPerSecond >= 1024)
            return Math.round(bytesPerSecond / 1024) + "K";
        return Math.round(bytesPerSecond) + "B";
    }

    FileView { id: netDev; path: "/proc/net/dev" }

    Timer {
        interval: root.updateInterval
        running: root.visible // stops when hidden (Settings > Extras > Bar)
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            netDev.reload();
            let rx = 0, tx = 0;
            for (const line of netDev.text().split("\n")) {
                const m = line.match(/^\s*([^:\s]+):\s*(\d+)(?:\s+\d+){7}\s+(\d+)/);
                if (!m || !/^(wl|en|eth|ww)/.test(m[1])) continue;
                rx += Number(m[2]);
                tx += Number(m[3]);
            }
            const now = Date.now();
            if (root.previous) {
                const seconds = (now - root.previous.t) / 1000;
                if (seconds > 0) {
                    root.rxRate = Math.max(0, (rx - root.previous.rx) / seconds);
                    root.txRate = Math.max(0, (tx - root.previous.tx) / seconds);
                }
            }
            root.previous = { rx: rx, tx: tx, t: now };
        }
    }

    TextMetrics {
        id: widest
        text: "99K" // room for the usual speeds; 100K+ and M widen the pill a little
        font.pixelSize: Appearance.font.pixelSize.small
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 0

        MaterialSymbol {
            text: "arrow_downward"
            iconSize: Appearance.font.pixelSize.normal
            color: Appearance.colors.colOnLayer1
        }
        StyledText {
            Layout.minimumWidth: widest.width
            text: root.human(root.rxRate)
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
        }
        MaterialSymbol {
            Layout.leftMargin: 6
            text: "arrow_upward"
            iconSize: Appearance.font.pixelSize.normal
            color: Appearance.colors.colOnLayer1
        }
        StyledText {
            Layout.minimumWidth: widest.width
            text: root.human(root.txRate)
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
        }
    }
}
