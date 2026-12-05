pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

/**
 * [rice-recovery] Synced lyrics (lrclib.net) for whatever's playing: this machine's media player
 * while it plays, otherwise the song NearbyMusic heard around you (its position is estimated from
 * Shazam's offset), otherwise a paused song. Read by the desktop now-playing card, ii's media card
 * (OverlayCardLyrics.qml), the bar pill's popup and, optionally, the bar's media pill.
 * Settings: OverlaySettings.options.lyrics (Settings > Extras).
 * Source of truth: ~/.local/share/ii-overlay/quickshell/Lyrics.qml
 * (installed into ii by ~/.local/share/ii-overlay/apply/music.sh).
 */
Singleton {
    id: root

    readonly property var options: OverlaySettings.options.lyrics
    readonly property bool enabled: options?.enable ?? true
    readonly property string scriptDir: Quickshell.env("HOME") + "/.local/share/ii-overlay/music"

    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property bool playerPlaying: (player?.isPlaying ?? false) && (player?.trackTitle ?? "") !== ""

    readonly property bool playerHasTrack: (player?.trackTitle ?? "") !== ""
    // "player" | "nearby" | "": as the desktop card picks its song, so a paused song keeps its lyrics
    // (and ii's media card doesn't shrink and grow on every pause)
    readonly property string source: playerPlaying ? "player"
        : (NearbyMusic.active && NearbyMusic.hasTrack) ? "nearby"
        : playerHasTrack ? "player" : ""
    readonly property string title: source === "player" ? (StringUtils.cleanMusicTitle(player.trackTitle) || player.trackTitle)
        : source === "nearby" ? NearbyMusic.track.title : ""
    readonly property string artist: source === "player" ? (player.trackArtist ?? "")
        : source === "nearby" ? NearbyMusic.track.artist : ""
    readonly property real playerLength: source === "player" ? (player?.length ?? 0) : 0
    readonly property string songKey: enabled && title ? `${title}\n${artist}` : ""

    property var lines: [] // [{ t: seconds, text }]
    property string plain: ""
    property bool instrumental: false
    property real lyricsDuration: 0 // lrclib's length of the song (used for nearby songs)
    property bool notFound: false
    readonly property bool loading: fetchProc.running
    readonly property bool hasSynced: lines.length > 0
    readonly property real duration: playerLength > 0 ? playerLength : lyricsDuration

    property real position: 0
    property int index: -1
    // Bounds-checked: lines and index change one after the other, so they can briefly disagree
    readonly property string currentLine: index >= 0 && index < lines.length ? (lines[index].text || "♪") : ""
    readonly property string previousLine: index >= 1 && index - 1 < lines.length ? (lines[index - 1].text || "♪") : ""
    readonly property string nextLine: index + 1 >= 0 && index + 1 < lines.length ? (lines[index + 1].text || "♪") : ""
    // For the bar: the current line when that option is on, else ""
    readonly property string barLine: (options?.inBar ?? false) && hasSynced && index >= 0 ? currentLine : ""

    function reset() {
        root.index = -1; // before emptying lines, so nothing reads past the end
        root.lines = [];
        root.plain = "";
        root.instrumental = false;
        root.lyricsDuration = 0;
        root.notFound = false;
        root.position = 0;
    }

    function fetch() {
        if (!root.songKey || fetchProc.running) return; // a running fetch re-checks when it ends
        if (fetchProc.key === root.songKey && (root.hasSynced || root.plain || root.notFound)) return;
        fetchProc.key = root.songKey;
        fetchProc.command = ["python3", "-I", `${root.scriptDir}/lyrics.py`, root.title, root.artist,
            root.playerLength > 0 ? String(Math.round(root.playerLength)) : ""];
        fetchProc.running = true;
    }

    function parseLrc(lrc) {
        const out = [];
        const stamp = /\[(\d+):(\d+(?:\.\d+)?)\]/g;
        for (const raw of lrc.split("\n")) {
            const text = raw.replace(/\[[^\]]*\]/g, "").trim();
            stamp.lastIndex = 0;
            let m;
            while ((m = stamp.exec(raw)) !== null) out.push({ t: parseInt(m[1]) * 60 + parseFloat(m[2]), text: text });
        }
        out.sort((a, b) => a.t - b.t);
        return out;
    }

    function tick() {
        let pos = 0;
        if (root.source === "player") {
            root.player.positionChanged(); // Mpris position isn't pushed; ask for a fresh value
            pos = root.player.position;
        } else if (root.source === "nearby") {
            pos = NearbyMusic.positionNow() + (root.options?.nearbyOffsetSeconds ?? 0);
        }
        root.position = pos;
        let lo = 0, hi = root.lines.length - 1, idx = -1;
        while (lo <= hi) {
            const mid = (lo + hi) >> 1;
            if (root.lines[mid].t <= pos + 0.15) { idx = mid; lo = mid + 1; } else { hi = mid - 1; }
        }
        if (idx !== root.index) root.index = idx;
    }

    onSongKeyChanged: {
        root.reset();
        debounce.restart();
    }

    Timer { // songs flick past when skipping: wait a moment before asking lrclib
        id: debounce
        interval: 700
        onTriggered: root.fetch()
    }

    Timer {
        interval: 200
        repeat: true
        running: root.enabled && root.hasSynced && root.source !== ""
        onTriggered: root.tick()
    }

    Process {
        id: fetchProc
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (fetchProc.key === root.songKey) {
                    try {
                        const r = JSON.parse(this.text.trim().split("\n").pop());
                        if (r.ok) {
                            root.lines = r.synced ? root.parseLrc(r.synced) : [];
                            root.plain = r.plain ?? "";
                            root.instrumental = r.instrumental ?? false;
                            root.lyricsDuration = r.duration ?? 0;
                            root.notFound = !r.synced && !r.plain && !r.instrumental;
                            root.tick();
                        } else {
                            fetchProc.key = ""; // network trouble: allow a retry on the next song change
                        }
                    } catch (e) {
                        fetchProc.key = "";
                    }
                }
                Qt.callLater(root.fetch); // the song may have changed while we were fetching
            }
        }
    }

    IpcHandler {
        target: "lyrics"

        function current(): string { return root.currentLine; }
        function status(): string {
            return JSON.stringify({ source: root.source, title: root.title, artist: root.artist, synced: root.lines.length,
                loading: root.loading, notFound: root.notFound, position: Math.round(root.position), line: root.currentLine });
        }
    }
}
