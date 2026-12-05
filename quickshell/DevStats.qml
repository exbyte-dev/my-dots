pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * [rice-recovery] GitHub stats for the desktop dev card, from ~/.local/share/ii-overlay/dev/dev-stats.py
 * (gh CLI). Refreshes every OverlaySettings.desktopCards.devRefreshMinutes while the card is on.
 * Source of truth: ~/.local/share/ii-overlay/quickshell/DevStats.qml (apply/desktop.sh)
 */
Singleton {
    id: root

    readonly property var options: OverlaySettings.options.desktopCards
    readonly property bool enabled: options?.dev ?? true
    readonly property string script: Quickshell.env("HOME") + "/.local/share/ii-overlay/dev/dev-stats.py"

    property var data: null
    property string error: ""
    property double updatedAt: 0
    readonly property bool loading: proc.running
    readonly property bool ready: data !== null

    function refresh() {
        if (!proc.running) proc.running = true;
    }

    Timer {
        interval: Math.max(5, root.options?.devRefreshMinutes ?? 15) * 60000
        running: root.enabled
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Timer { // GitHub hiccups ("unexpected EOF"): try again soon instead of waiting a full interval
        id: retry
        interval: 120000
        onTriggered: if (root.enabled) root.refresh()
    }

    Process {
        id: proc
        command: ["python3", "-I", root.script]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(this.text.trim().split("\n").pop());
                    if (r.ok) {
                        root.data = r;
                        root.error = "";
                        root.updatedAt = Date.now();
                        retry.stop();
                    } else {
                        root.error = r.error ?? "";
                        retry.restart();
                    }
                } catch (e) {
                    root.error = this.text.trim() || "dev-stats.py failed";
                    retry.restart();
                }
            }
        }
    }

    IpcHandler {
        target: "devStats"

        function refresh(): void { root.refresh(); }
        function summary(): string {
            if (!root.data) return root.error || "loading";
            return `${root.data.total} contributions, streak ${root.data.streak}, ${root.data.authored.count} open PRs, ${root.data.reviews.count} reviews`;
        }
    }
}
