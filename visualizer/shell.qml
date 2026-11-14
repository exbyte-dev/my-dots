// [rice-recovery] Bottom audio visualizer for ii (v2).
// Full-width vertical bars rising from the bottom edge, mirrored around the
// center (cava stereo), in ii's accent color. Settings > Extras controls it
// (~/.config/illogical-impulse/overlay.json, read live; never written here).
//
// - Shown only where it makes sense: enabled, not blocked by battery mode, no
//   fullscreen window, and (by default) only on an empty workspace.
// - cava runs only while at least one screen shows the bars, so it costs
//   nothing while you work.
// - Layer: Bottom (above the wallpaper, below windows and the dock). ii draws
//   its wallpaper on the same layer and recreates that surface on reloads,
//   which would cover the bars; so the window re-maps itself whenever
//   "openlayer>>quickshell:background" is seen. Clicks pass through.
// Started and supervised by run.sh (custom/execs.lua); Super+Alt+V toggles.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.UPower

ShellRoot {
    id: root

    readonly property real cornerRadius: 6
    readonly property real barWidthFraction: 0.65
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    // ---- settings (read only) ----
    FileView {
        path: Quickshell.env("HOME") + "/.config/illogical-impulse/overlay.json"
        watchChanges: true
        onFileChanged: reload()

        JsonAdapter {
            id: settings
            property JsonObject visualizer: JsonObject {
                property bool enable: true
                property bool emptyWorkspacesOnly: true
                property int heightPercent: 22
                property int opacityPercent: 50
                property int bars: 34
                property int onBattery: 1 // 0: off, 1: 30 fps, 2: 60 fps
            }
        }
    }
    readonly property var cfg: settings.visualizer

    // ---- ii's accent color ----
    property color primary: "#ffb1c5"
    FileView {
        id: colorsFile
        path: Quickshell.env("HOME") + "/.local/state/quickshell/user/generated/colors.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const c = JSON.parse(colorsFile.text());
                if (c.primary) root.primary = c.primary;
            } catch (e) {
                console.warn("visualizer: could not read colors.json:", e);
            }
        }
    }

    // ---- when to show ----
    readonly property bool batteryBlocked: UPower.onBattery && root.cfg.onBattery === 0
    function showOn(monitor) {
        if (!root.cfg.enable || root.batteryBlocked || !monitor) return false;
        const ws = monitor.activeWorkspace;
        if (!ws || ws.hasFullscreen) return false;
        if (root.cfg.emptyWorkspacesOnly && ws.toplevels.values.length > 0) return false;
        return true;
    }
    readonly property bool anyVisible: Hyprland.monitors.values.some(m => root.showOn(m))

    // Re-map above ii's wallpaper surface when ii recreates it.
    property bool remapping: false
    Timer {
        id: remapTimer
        interval: 150
        onTriggered: root.remapping = false
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "openlayer" && event.data.trim() === "quickshell:background") {
                root.remapping = true;
                remapTimer.restart();
            }
        }
    }

    // ---- cava (config generated from settings) ----
    property var values: [] // 0..1 per bar
    readonly property int fps: (UPower.onBattery && root.cfg.onBattery === 1) ? 30 : 60
    readonly property int barCount: Math.max(2, root.cfg.bars - root.cfg.bars % 2) // stereo needs an even count
    readonly property string cavaConfig:
        "[general]\nframerate = " + root.fps + "\nautosens = 1\nbars = " + root.barCount + "\n\n"
        + "[output]\nmethod = raw\nraw_target = /dev/stdout\ndata_format = ascii\nascii_max_range = 1000\nchannels = stereo\n\n"
        + "[smoothing]\nnoise_reduction = 40\n"

    onCavaConfigChanged: {
        if (cava.running) {
            cava.running = false;
            cavaRestart.restart();
        }
    }
    Timer {
        id: cavaRestart
        interval: 200
        onTriggered: cava.running = Qt.binding(() => root.anyVisible)
    }

    Process {
        id: cava
        running: root.anyVisible
        command: ["bash", "-c", "printf '%s' \"$1\" > \"$2\" && exec cava -p \"$2\"", "cava-wrap",
                  root.cavaConfig, root.runtimeDir + "/ii-visualizer-cava.conf"]
        onRunningChanged: if (!running) root.values = []
        stdout: SplitParser {
            onRead: data => {
                const v = data.split(";").filter(s => s.length > 0).map(s => Math.min(1, Number(s) / 1000));
                if (v.length > 0) root.values = v;
            }
        }
    }

    // ---- one window per screen ----
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
            visible: root.showOn(hyprMonitor) && !root.remapping

            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "ii-overlay-visualizer" // not "quickshell:*": ii blurs those
            exclusionMode: ExclusionMode.Ignore
            anchors {
                bottom: true
                left: true
                right: true
            }
            implicitHeight: Math.round(modelData.height * root.cfg.heightPercent / 100)
            color: "transparent"
            mask: Region {} // empty input region: clicks go straight through

            Item {
                id: area
                anchors.fill: parent

                Repeater {
                    model: root.values.length

                    Rectangle {
                        required property int index
                        readonly property real slot: area.width / root.values.length
                        readonly property real level: root.values[index] ?? 0

                        width: slot * root.barWidthFraction
                        x: index * slot + (slot - width) / 2
                        // Extend past the bottom edge so only the top corners look rounded.
                        height: level * area.height + root.cornerRadius
                        y: area.height - level * area.height
                        radius: root.cornerRadius
                        color: Qt.rgba(root.primary.r, root.primary.g, root.primary.b, root.cfg.opacityPercent / 100)
                        visible: level > 0.005
                    }
                }
            }
        }
    }
}
