// [rice-recovery] Bottom audio visualizer for ii (Phase 4d).
// Full-width vertical bars rising from the bottom edge, on the layer-shell
// Bottom layer: above the wallpaper, below windows and the dock. Clicks pass
// through. cava raw ascii output, stereo (mirrored around the center), 34 bars.
// Color: ii's generated primary at ~50% opacity; follows wallpaper changes.
// Hidden on a screen whose active workspace has a fullscreen window.
// 60 fps on AC, 30 fps on battery.
// Started and supervised by run.sh (custom/execs.lua); Super+Alt+V toggles.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.UPower

ShellRoot {
    id: root

    readonly property int barCount: 34
    readonly property real heightFraction: 0.22  // peaks reach ~22% of screen height
    readonly property real barWidthFraction: 0.65 // bar width / slot width
    readonly property real cornerRadius: 6
    readonly property real barOpacity: 0.5
    readonly property string dir: Quickshell.env("HOME") + "/.local/share/ii-overlay/visualizer"

    property var values: []           // 0..1 per bar
    property color primary: "#ffb1c5" // replaced by ii's generated color

    // ii's generated Material You colors (rewritten on every wallpaper change)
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

    // cava, restarted with the other config when the power source changes
    readonly property string cavaConfig: root.dir + (UPower.onBattery ? "/cava-30.conf" : "/cava-60.conf")
    onCavaConfigChanged: {
        cava.running = false;
        Qt.callLater(() => { cava.running = true; });
    }

    Process {
        id: cava
        running: true
        command: ["cava", "-p", root.cavaConfig]
        stdout: SplitParser {
            onRead: data => {
                const v = data.split(";").filter(s => s.length > 0).map(s => Math.min(1, Number(s) / 1000));
                if (v.length > 0) root.values = v;
            }
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
            visible: !(hyprMonitor?.activeWorkspace?.hasFullscreen ?? false)

            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "ii-overlay-visualizer" // not "quickshell:*": ii blurs those
            exclusionMode: ExclusionMode.Ignore
            anchors {
                bottom: true
                left: true
                right: true
            }
            implicitHeight: Math.round(modelData.height * root.heightFraction)
            color: "transparent"
            mask: Region {} // empty input region: clicks go straight through

            Item {
                id: area
                anchors.fill: parent

                Repeater {
                    model: root.barCount

                    Rectangle {
                        required property int index
                        readonly property real slot: area.width / root.barCount
                        readonly property real level: root.values[index] ?? 0

                        width: slot * root.barWidthFraction
                        x: index * slot + (slot - width) / 2
                        // Extend past the bottom edge by the radius so only the
                        // top corners show as rounded.
                        height: level * area.height + root.cornerRadius
                        y: area.height - level * area.height
                        radius: root.cornerRadius
                        color: Qt.rgba(root.primary.r, root.primary.g, root.primary.b, root.barOpacity)
                        visible: level > 0.005
                    }
                }
            }
        }
    }
}
