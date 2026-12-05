pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * [rice-recovery] Battery care: Dell "Custom" charging that stops at OverlaySettings.batteryCare.end
 * (default 80%) while plugged in, vs Dell's "Adaptive". Reads and writes BAT0's sysfs through
 * ~/.local/share/ii-overlay/battery/battery-care.sh; writing needs apply/battery-care.sh once.
 * Source of truth: ~/.local/share/ii-overlay/quickshell/BatteryCare.qml (apply/battery.sh)
 */
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.local/share/ii-overlay/battery/battery-care.sh"
    readonly property int start: OverlaySettings.options.batteryCare?.start ?? 75
    readonly property int end: OverlaySettings.options.batteryCare?.end ?? 80

    property bool supported: false
    property bool on: false
    property bool writable: false
    property string type: ""
    property int currentStart: 0
    property int currentEnd: 0
    readonly property bool busy: proc.running

    function refresh() {
        root.run(["status"]);
    }
    function setOn(value) {
        if (!root.writable) {
            Quickshell.execDetached(["notify-send", Translation.tr("Battery care needs a one-time setup"),
                Translation.tr("Run ~/.local/share/ii-overlay/apply/battery-care.sh in a terminal (it asks for your password)"),
                "-a", "Shell"]);
            return;
        }
        root.run(value ? ["on", String(root.start), String(root.end)] : ["off"]);
    }
    function toggle() {
        root.setOn(!root.on);
    }
    function run(args) {
        if (proc.running) return;
        proc.command = [root.script].concat(args);
        proc.running = true;
    }

    Component.onCompleted: refresh()

    Timer { // the firmware can change it too (e.g. Dell's BIOS); keep the tile honest
        interval: 120000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(this.text.trim().split("\n").pop());
                    root.supported = r.supported;
                    root.on = r.on;
                    root.writable = r.writable;
                    root.type = r.type;
                    root.currentStart = r.start;
                    root.currentEnd = r.end;
                } catch (e) {}
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (this.text.trim().length > 0)
                    Quickshell.execDetached(["notify-send", Translation.tr("Battery care"), this.text.trim(), "-a", "Shell"]);
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) root.refresh();
        }
    }

    IpcHandler {
        target: "batteryCare"

        function toggle(): void { root.toggle(); }
        function on(): void { root.setOn(true); }
        function off(): void { root.setOn(false); }
        function status(): string {
            return JSON.stringify({ on: root.on, type: root.type, start: root.currentStart, end: root.currentEnd, writable: root.writable });
        }
    }
}
