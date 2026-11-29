pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

/**
 * [rice-recovery] "Now playing nearby": keeps recognizing the music around you with songrec.
 *
 * Duty-cycled to save battery: each check listens for at most `listenWindow` seconds (it stops
 * the moment Shazam matches), then the mic rests for `pauseInterval` seconds, or
 * `idlePauseInterval` once nothing has been recognized for a while. It can also pause itself on
 * battery. Everything it recognizes goes into a history file ("Heard today").
 * Settings: OverlaySettings.options.nearbyMusic (Settings > Extras).
 * Source of truth: ~/.local/share/ii-overlay/quickshell/NearbyMusic.qml
 * (installed into ii by ~/.local/share/ii-overlay/apply-music.sh).
 */
Singleton {
    id: root

    readonly property var options: OverlaySettings.options.nearbyMusic
    readonly property bool enabled: options?.enable ?? false
    readonly property string scriptDir: Quickshell.env("HOME") + "/.local/share/ii-overlay/music"

    // Pause on battery (Settings > Extras > Nearby music)
    readonly property bool batteryPaused: {
        if (!UPower.onBattery) return false;
        const mode = root.options?.onBattery ?? 1;
        if (mode === 2) return true;
        if (mode === 1) return (UPower.displayDevice?.percentage ?? 1) * 100 < (root.options?.batteryThreshold ?? 30);
        return false;
    }
    readonly property bool active: enabled && !batteryPaused
    readonly property bool listening: pollProc.running

    // { title, artist, url, spotifyUri, coverArt, heardAt (ms), offset (s into the song when heard) } or null
    property var track: null
    readonly property bool hasTrack: track !== null
    readonly property string trackText: hasTrack ? (track.artist ? `${track.title} • ${track.artist}` : track.title) : ""

    property int misses: 0
    property bool errored: false
    readonly property bool idle: !hasTrack && misses >= (options?.clearAfterMisses ?? 2)

    // Ticks while a track is shown so "x min ago" stays current
    property double now: Date.now()
    property double checkStartedAt: 0
    // songrec always sends Shazam a 12 s window ending at the request (silence-padded early on), and
    // Shazam's offset is the song position at the start of that window. Measured on this machine:
    // song position when the answer arrives = offset + 12 s window + ~1.2 s request time.
    readonly property real syncLead: 13.2

    // History: newest first, capped
    property var history: []
    readonly property int historyLimit: 300
    readonly property var today: {
        const start = new Date(root.now);
        start.setHours(0, 0, 0, 0);
        return root.history.filter(h => h.heardAt >= start.getTime());
    }

    function setEnabled(value) {
        OverlaySettings.options.nearbyMusic.enable = value;
    }
    function toggle() {
        setEnabled(!root.enabled);
    }
    function open(entry) {
        const t = entry ?? root.track;
        if (!t) return;
        if (t.spotifyUri) Qt.openUrlExternally(t.spotifyUri);
        else if (t.url) Qt.openUrlExternally(t.url);
    }
    function openTrack() {
        root.open(root.track);
    }
    function agoText(ms) {
        if (!ms) return "";
        const mins = Math.floor((root.now - ms) / 60000);
        if (mins < 1) return Translation.tr("just now");
        if (mins < 60) return Translation.tr("%1 min ago").arg(mins);
        const d = new Date(ms);
        return d.toLocaleTimeString(Qt.locale(), "hh:mm");
    }
    function heardAgoText() {
        return root.hasTrack ? root.agoText(root.track.heardAt) : "";
    }
    // Where the nearby song is right now, in seconds (estimate: Shazam's offset + time since)
    function positionNow() {
        if (!root.hasTrack) return 0;
        return root.track.offset + (Date.now() - root.track.heardAt) / 1000;
    }
    function spotifyUriFor(t) {
        // Shazam ships a Spotify search deeplink; build the same thing if it's missing
        const provider = (t.hub?.providers ?? []).find(p => p.type === "SPOTIFY");
        const uri = provider?.actions?.find(a => (a.uri ?? "").startsWith("spotify:"))?.uri;
        if (uri) return uri;
        const query = `${t.title ?? ""} ${t.subtitle ?? ""}`.trim();
        return query ? `spotify:search:${encodeURIComponent(query)}` : "";
    }

    function poll() {
        if (!root.active || pollProc.running) return;
        pauseTimer.stop();
        pollProc.pending = 2;
        pollProc.output = "";
        pollProc.code = -1;
        root.checkStartedAt = Date.now();
        pollProc.running = true;
    }

    function registerMiss() {
        root.misses += 1;
        if (root.misses >= root.options.clearAfterMisses) root.track = null;
    }

    function remember(t) {
        const last = root.history.length > 0 ? root.history[0] : null;
        const entry = { title: t.title, artist: t.artist, url: t.url, spotifyUri: t.spotifyUri, coverArt: t.coverArt, heardAt: t.heardAt };
        if (last && last.title === t.title && last.artist === t.artist && t.heardAt - last.lastHeardAt < 15 * 60000) {
            // same song still playing: just note it's still being heard
            const updated = Object.assign({}, last, { lastHeardAt: t.heardAt });
            root.history = [updated].concat(root.history.slice(1));
        } else {
            entry.lastHeardAt = t.heardAt;
            root.history = [entry].concat(root.history).slice(0, root.historyLimit);
        }
        historyFile.setText(JSON.stringify(root.history));
    }

    function handleResult(exitCode, text) {
        if (!root.active) return;

        if (exitCode === 0 && text.trim().length > 0) {
            try {
                const obj = JSON.parse(text);
                const t = obj.track;
                const heardAt = Date.now();
                root.track = {
                    title: t.title ?? "",
                    artist: t.subtitle ?? "",
                    url: t.url ?? "",
                    spotifyUri: root.spotifyUriFor(t),
                    coverArt: t.images?.coverart ?? "",
                    heardAt: heardAt,
                    offset: (obj.matches?.[0]?.offset ?? 0) + root.syncLead
                };
                root.now = heardAt;
                root.misses = 0;
                root.errored = false;
                root.remember(root.track);
            } catch (e) {
                root.registerMiss();
            }
        } else if (exitCode === 1) {
            // songrec missing or audio device not found: tell the user once, keep retrying slowly
            if (!root.errored) {
                Quickshell.execDetached(["notify-send", Translation.tr("Nearby music"),
                    Translation.tr("Can't listen right now. Make sure songrec is installed and a microphone is available"),
                    "-a", "Shell"]);
            }
            root.errored = true;
            root.track = null;
        } else {
            root.errored = false;
            root.registerMiss();
        }
        pauseTimer.restart();
    }

    onActiveChanged: {
        if (root.active) {
            root.errored = false;
            root.misses = 0;
            startTimer.restart(); // short delay lets a just-stopped check finish exiting
        } else {
            startTimer.stop();
            pauseTimer.stop();
            pollProc.running = false;
            root.track = null;
            root.misses = 0;
            root.errored = false;
        }
    }
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/ii-overlay"
    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.stateDir]); // for the history file
        if (root.active) startTimer.restart();
    }

    Timer {
        id: startTimer
        repeat: false
        interval: 500
        onTriggered: root.poll()
    }

    Timer {
        id: pauseTimer
        repeat: false
        interval: 1000 * (root.errored ? Math.max(60, root.options?.idlePauseInterval ?? 30)
                        : root.idle ? (root.options?.idlePauseInterval ?? 30)
                        : (root.options?.pauseInterval ?? 10))
        onTriggered: root.poll()
    }

    Timer {
        running: root.hasTrack || root.today.length > 0
        repeat: true
        interval: 30000
        onTriggered: root.now = Date.now()
    }

    FileView {
        id: historyFile
        path: root.stateDir + "/nearby-history.json"
        atomicWrites: true
        blockWrites: false
        watchChanges: true // edits to the file (e.g. removing an entry) show up right away
        onFileChanged: reload()
        onLoaded: {
            try {
                const list = JSON.parse(historyFile.text());
                if (Array.isArray(list)) root.history = list;
            } catch (e) {}
        }
    }

    Process {
        id: pollProc
        // stdout and exit arrive as separate signals; handle the result once both are in
        property int pending: 0
        property string output: ""
        property int code: -1
        function settle() {
            pending -= 1;
            if (pending === 0) root.handleResult(code, output);
        }

        command: [
            `${root.scriptDir}/recognize-once.sh`,
            "-w", String(root.options?.listenWindow ?? 25),
            "-i", String(Config.options.musicRecognition.interval),
            "-s", root.options?.source === "monitor" ? "monitor" : "input"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                pollProc.output = this.text;
                pollProc.settle();
            }
        }
        onExited: (exitCode, exitStatus) => {
            pollProc.code = exitCode;
            pollProc.settle();
        }
    }

    IpcHandler {
        target: "nearbyMusic"

        function toggle(): void { root.toggle(); }
        function enable(): void { root.setEnabled(true); }
        function disable(): void { root.setEnabled(false); }
        function current(): string { return root.trackText; }
        function today(): string {
            return root.today.map(h => `${root.agoText(h.heardAt)}  ${h.title} - ${h.artist}`).join("\n");
        }
    }
}
