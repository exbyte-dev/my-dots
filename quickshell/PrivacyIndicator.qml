import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// [rice-recovery] Mic / camera in use, like Android's privacy indicator. Hover: which apps.
// Mic: apps recording from an input (pactl source-outputs). Captures of the speakers' monitor
// (the visualizer, screen recorders grabbing system sound) don't count. Updated on PulseAudio
// events (pactl subscribe), so it shows up within a moment.
// Camera: a process holding /dev/video* open. PipeWire only opens the camera while something
// streams from it, so when it's PipeWire, the streaming apps are looked up in pw-dump. Every 3 s.
// Source of truth: ~/.local/share/ii-overlay/quickshell/PrivacyIndicator.qml
// (installed next to OverlayBarContent.qml by ~/.local/share/ii-overlay/apply/bar-layout.sh).
MouseArea {
    id: root
    property var micApps: []
    property var camApps: []
    readonly property bool micActive: micApps.length > 0
    readonly property bool camActive: camApps.length > 0
    // The bar reads `shown`, not `visible` (a hidden island's child always reads visible: false)
    readonly property bool shown: micActive || camActive
    property color iconColor: Appearance.colors.colOnPrimary

    visible: shown
    implicitWidth: row.implicitWidth
    implicitHeight: Appearance.sizes.barHeight
    hoverEnabled: true
    acceptedButtons: Qt.NoButton

    // ---- microphone ----
    property bool micDirty: false
    function refreshMic() {
        if (micQuery.running) root.micDirty = true;
        else micQuery.running = true;
    }

    Process {
        id: micQuery
        running: true
        command: ["sh", "-c", "pactl -f json list source-outputs; echo; echo @@; pactl list short sources"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [outputs, sources] = text.split("\n@@\n");
                const monitors = new Set((sources ?? "").split("\n")
                    .map(l => l.split("\t")).filter(f => (f[1] ?? "").endsWith(".monitor")).map(f => Number(f[0])));
                let apps = [];
                try {
                    for (const so of JSON.parse(outputs.trim() || "[]")) {
                        const p = so.properties ?? {};
                        if (p["stream.capture.sink"] === "true" || p["stream.monitor"] === "true" || monitors.has(so.source))
                            continue;
                        const name = p["application.name"] || p["application.process.binary"] || p["node.name"] || "Unknown app";
                        if (!apps.includes(name)) apps.push(name);
                    }
                } catch (e) {
                    console.warn("[PrivacyIndicator] pactl:", e);
                }
                root.micApps = apps;
            }
        }
        onExited: if (root.micDirty) {
            root.micDirty = false;
            running = true;
        }
    }

    Process { // one line per PulseAudio event; recording streams coming and going re-run the query
        id: micEvents
        running: true
        command: ["pactl", "subscribe"]
        stdout: SplitParser {
            onRead: line => {
                if (line.includes("source-output")) micDebounce.restart();
            }
        }
        onExited: micEventsRestart.restart() // e.g. PipeWire restarted
    }
    Timer {
        id: micDebounce
        interval: 150
        onTriggered: root.refreshMic()
    }
    Timer {
        id: micEventsRestart
        interval: 3000
        onTriggered: {
            micEvents.running = true;
            root.refreshMic();
        }
    }

    // ---- camera ----
    Process {
        id: camQuery
        command: ["sh", "-c", `
            names=$(for p in $(fuser /dev/video* 2>/dev/null); do ps -o comm= -p "$p"; done | sort -u)
            [ -n "$names" ] || exit 0
            echo "$names" | grep -vxE 'pipewire|wireplumber'
            if echo "$names" | grep -qxE 'pipewire|wireplumber'; then
                pw-dump 2>/dev/null | jq -r '.[] | select(.type == "PipeWire:Interface:Node")
                    | select(.info.props["media.class"] == "Stream/Input/Video" and .info.state == "running")
                    | .info.props["application.name"] // .info.props["node.name"]' | sort -u | grep . || echo "PipeWire client"
            fi`]
        stdout: StdioCollector {
            onStreamFinished: root.camApps = text.split("\n").map(s => s.trim()).filter(s => s.length > 0)
                .filter((s, i, all) => all.indexOf(s) === i)
        }
    }
    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!camQuery.running) camQuery.running = true
    }

    // ---- look ----
    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 2

        MaterialSymbol {
            visible: root.camActive
            text: "videocam"
            fill: 1
            iconSize: Appearance.font.pixelSize.larger
            color: root.iconColor
        }
        MaterialSymbol {
            visible: root.micActive
            text: "mic"
            fill: 1
            iconSize: Appearance.font.pixelSize.larger
            color: root.iconColor
        }
    }

    StyledPopup {
        hoverTarget: root

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 4

            StyledPopupHeaderRow {
                icon: "privacy_tip"
                label: Translation.tr("In use")
            }
            StyledPopupValueRow {
                visible: root.camActive
                icon: "videocam"
                label: Translation.tr("Camera:")
                value: root.camApps.join(", ")
            }
            StyledPopupValueRow {
                visible: root.micActive
                icon: "mic"
                label: Translation.tr("Microphone:")
                value: root.micApps.join(", ")
            }
        }
    }
}
