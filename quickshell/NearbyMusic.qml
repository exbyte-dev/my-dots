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
 * music/nearby-listen.py keeps the last few seconds of mic audio in memory. Each check sends
 * Shazam the last 8 s of it (one request, ~2 s), then waits `pauseInterval` seconds, or
 * `idlePauseInterval` once nothing has been recognized for a while (2 x `pauseInterval` if there's
 * still sound, e.g. talk, since music may come back any moment). When a sound starts after
 * quiet (music in a quiet room, the next song after a gap), it checks right away instead of
 * waiting out the rest; a sound that turns out not to be music mutes that for a while (backoff).
 * It can pause itself on battery. Everything it recognizes goes into a history file ("Heard today").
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
    readonly property bool listening: listenProc.running
    readonly property string source: options?.source === "monitor" ? "monitor" : "input"

    // { title, artist, url, spotifyUri, coverArt, heardAt (ms), offset (s into the song when heard) } or null
    property var track: null
    readonly property bool hasTrack: track !== null
    readonly property string trackText: hasTrack ? (track.artist ? `${track.title} • ${track.artist}` : track.title) : ""

    property int misses: 0
    property bool errored: false
    readonly property bool idle: !hasTrack && misses >= (options?.clearAfterMisses ?? 2)

    // Ticks while a track is shown so "x min ago" stays current
    property double now: Date.now()
    property double lastMatchAt: 0

    // Check pacing. A check costs one Shazam request, which rate-limits (HTTP 429) if asked too often.
    readonly property int restMs: 1000 * Math.max(3, options?.pauseInterval ?? 5)
    readonly property int idleRestMs: 1000 * Math.max(5, options?.idlePauseInterval ?? 30)
    // nothing recognized, but there is sound (talk, a video, a song Shazam doesn't know): look sooner
    readonly property int soundIdleRestMs: Math.min(idleRestMs, 2 * restMs)
    readonly property int soundCheckDelayMs: 5000 // after a sound starts, so ~6 s of it is in the clip
    readonly property int keepTrackMs: 20000 // misses don't clear a song heard less than this ago
    property bool checking: false
    property bool checkFromSound: false
    property bool nextFromSound: false
    property double nextCheckAt: 0
    property int soundStrikes: 0 // sound-triggered checks in a row that found nothing
    property double soundMutedUntil: 0
    property bool expectExit: false
    property var recentHeard: [] // [{ key, at }]: what Shazam named in the last minute, oldest first
    property var offsetDoubt: null // { title, pos, at }: a match that put the song somewhere else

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

    // "Otis (feat. Otis Redding)" by "JAY-Z & Kanye West" and "Otis (feat. Kanye West)" by "JAY-Z" are
    // the same song: Shazam answers with either catalog entry from one check to the next.
    function baseTitle(title) {
        return (title ?? "").toLowerCase().replace(/[(\[][^)\]]*[)\]]/g, "").replace(/ - .*$/, "")
            .replace(/[\s.,'’"!?:;&\-_\/\\]+/g, " ").trim();
    }
    function mainArtist(artist) {
        return (artist ?? "").toLowerCase().split(/\s*(?:&|,|\bfeat\.?|\bft\.|\bx\b|\band\b)\s*/)[0].trim();
    }
    function songKey(t) {
        return `${root.baseTitle(t.title)}\n${root.mainArtist(t.artist)}`;
    }
    function sameSong(a, b) {
        if (!a || !b) return false;
        if (a.title === b.title && a.artist === b.artist) return true;
        const base = root.baseTitle(a.title);
        return base !== "" && base === root.baseTitle(b.title) && root.mainArtist(a.artist) === root.mainArtist(b.artist);
    }

    function startListening() {
        if (!root.active || listenProc.running) return;
        root.checking = false;
        listenProc.running = true;
    }
    function stopListening() {
        checkTimer.stop();
        checkWatchdog.stop();
        restartTimer.stop();
        root.checking = false;
        root.expectExit = listenProc.running;
        listenProc.running = false;
    }
    function scheduleCheck(ms, fromSound) {
        root.nextFromSound = fromSound;
        root.nextCheckAt = Date.now() + ms;
        checkTimer.interval = Math.max(0, ms);
        checkTimer.restart();
    }
    function check() {
        if (!root.active || !listenProc.running || root.checking) return;
        checkTimer.stop();
        root.checking = true;
        root.checkFromSound = root.nextFromSound;
        root.nextFromSound = false;
        checkWatchdog.restart();
        listenProc.write("check\n");
    }
    function finishCheck(matched, heardSound) {
        checkWatchdog.stop();
        root.checking = false;
        if (matched) {
            root.soundStrikes = 0;
        } else if (root.checkFromSound) {
            // that sound wasn't music we know: ignore sounds for a while, longer each time
            root.soundStrikes += 1;
            root.soundMutedUntil = Date.now() + Math.min(300000, 20000 * Math.pow(2, root.soundStrikes - 1));
        }
        root.scheduleCheck(!root.idle ? root.restMs : heardSound ? root.soundIdleRestMs : root.idleRestMs, false);
    }
    function soundStarted() {
        if (!root.active || root.checking || Date.now() < root.soundMutedUntil) return;
        if (checkTimer.running && root.nextCheckAt - Date.now() <= root.soundCheckDelayMs) return; // one's due anyway
        root.scheduleCheck(root.soundCheckDelayMs, true);
    }

    function registerMiss() {
        root.misses += 1;
        if (root.misses >= root.options.clearAfterMisses && Date.now() - root.lastMatchAt >= root.keepTrackMs)
            root.track = null;
    }

    function remember(t) {
        let last = root.history.length > 0 ? root.history[0] : null;
        const before = root.history.length > 1 ? root.history[1] : null;
        if (last && before && !root.sameSong(last, t) && root.sameSong(before, t)
            && last.lastHeardAt === last.heardAt && t.heardAt - before.lastHeardAt < 90000) {
            // heard once between two hearings of this song: Shazam naming another entry, drop it
            root.history = root.history.slice(1);
            last = before;
        }
        const entry = { title: t.title, artist: t.artist, url: t.url, spotifyUri: t.spotifyUri, coverArt: t.coverArt, heardAt: t.heardAt };
        if (last && root.sameSong(last, t) && t.heardAt - last.lastHeardAt < 15 * 60000) {
            // same song still playing: just note it's still being heard
            const updated = Object.assign({}, last, { lastHeardAt: t.heardAt });
            root.history = [updated].concat(root.history.slice(1));
        } else {
            entry.lastHeardAt = t.heardAt;
            root.history = [entry].concat(root.history).slice(0, root.historyLimit);
        }
        historyFile.setText(JSON.stringify(root.history));
    }

    // Shazam sometimes places a repeated part (a chorus) elsewhere in the song. Move the song's
    // timeline, which the lyrics follow, only if the new position is about where it should be, or
    // two answers in a row agree on it (a seek, a video looping).
    function offsetAgrees(next, heardAt) {
        const d = root.offsetDoubt;
        root.offsetDoubt = null;
        if (Math.abs(next.offset - root.positionNow()) <= 4) return true;
        if (d && d.title === next.title && Math.abs(d.pos + (heardAt - d.at) / 1000 - next.offset) <= 4) return true;
        root.offsetDoubt = { title: next.title, pos: next.offset, at: heardAt };
        return false;
    }

    // obj: { clipEnd (epoch ms), clipSecs, result: songrec's JSON }
    function handleMatch(obj) {
        const res = obj.result;
        const t = res.track;
        const heardAt = Date.now();
        const next = {
            title: t.title ?? "",
            artist: t.subtitle ?? "",
            url: t.url ?? "",
            spotifyUri: root.spotifyUriFor(t),
            coverArt: t.images?.coverart ?? "",
            heardAt: heardAt,
            // Shazam's offset is the song position at the start of the clip
            offset: (res.matches?.[0]?.offset ?? 0) + (obj.clipSecs ?? 0) + Math.max(0, heardAt - (obj.clipEnd ?? heardAt)) / 1000
        };
        const key = root.songKey(next);
        root.recentHeard = root.recentHeard.filter(h => heardAt - h.at < 60000).concat([{ key: key, at: heardAt }]);
        const current = root.track;
        let keep = false;
        if (current && root.sameSong(current, next)) {
            // another catalog entry of the song on screen: keep it (and its timing, which the
            // lyrics follow); the other entry's song position can differ by seconds
            keep = current.title !== next.title || !root.offsetAgrees(next, heardAt);
        } else if (current) {
            // Shazam can flip between two entries for one sound (a song, and a DJ mix with it in).
            // A song not named in the last minute shows right away; one that was only takes over
            // once it's been named at least as often as the one on screen.
            const count = k => root.recentHeard.filter(h => h.key === k).length;
            keep = count(key) > 1 && count(key) < count(root.songKey(current));
        }
        root.track = keep ? Object.assign({}, current, { heardAt: heardAt, offset: root.positionNow() }) : next;
        root.now = heardAt;
        root.lastMatchAt = heardAt;
        root.misses = 0;
        root.errored = false;
        root.remember(root.track);
    }

    function handleLine(line) {
        if (line === "ready") {
            root.errored = false;
            root.scheduleCheck(0, false); // the listener answers once it has heard enough
        } else if (line === "sound") {
            root.soundStarted();
        } else if (line === "miss" || line === "miss sound") {
            if (!root.checking) return;
            root.registerMiss();
            root.finishCheck(false, line === "miss sound");
        } else if (line.startsWith("match ")) {
            if (!root.checking) return;
            let matched = false;
            try {
                root.handleMatch(JSON.parse(line.slice(6)));
                matched = true;
            } catch (e) {
                root.registerMiss();
            }
            root.finishCheck(matched, true);
        }
    }

    function listenerFailed() {
        // couldn't record (no mic, source gone) or songrec missing: tell the user once, retry slowly
        if (!root.errored) {
            Quickshell.execDetached(["notify-send", Translation.tr("Nearby music"),
                Translation.tr("Can't listen right now. Make sure songrec is installed and a microphone is available"),
                "-a", "Shell"]);
        }
        root.errored = true;
        root.track = null;
        restartTimer.restart();
    }

    onActiveChanged: {
        if (root.active) {
            root.errored = false;
            root.misses = 0;
            root.soundStrikes = 0;
            root.soundMutedUntil = 0;
            root.recentHeard = [];
            startTimer.restart(); // short delay lets a just-stopped listener finish exiting
        } else {
            startTimer.stop();
            root.stopListening();
            root.track = null;
            root.misses = 0;
            root.errored = false;
        }
    }
    onSourceChanged: {
        // mic <-> system sound: restart the listener on the other source
        if (!root.active) return;
        if (listenProc.running) root.stopListening(); // onExited starts it again
        else startTimer.restart();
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
        onTriggered: root.startListening()
    }

    Timer {
        id: checkTimer
        repeat: false
        onTriggered: root.check()
    }

    Timer {
        // a check that never answers (shouldn't happen) counts as a miss, so checks keep going
        id: checkWatchdog
        repeat: false
        interval: 30000
        onTriggered: {
            if (!root.checking) return;
            root.registerMiss();
            root.finishCheck(false, false);
        }
    }

    Timer {
        id: restartTimer
        repeat: false
        interval: 1000 * Math.max(60, root.options?.idlePauseInterval ?? 30)
        onTriggered: root.startListening()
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
        id: listenProc
        stdinEnabled: true
        command: ["python3", "-I", `${root.scriptDir}/nearby-listen.py`, "-s", root.source]
        stdout: SplitParser {
            onRead: line => root.handleLine(line)
        }
        onExited: (exitCode, exitStatus) => {
            checkTimer.stop();
            checkWatchdog.stop();
            root.checking = false;
            if (root.expectExit) {
                root.expectExit = false;
                if (root.active) startTimer.restart(); // a restart (source changed)
                return;
            }
            if (root.active) root.listenerFailed();
        }
    }

    IpcHandler {
        target: "nearbyMusic"

        function toggle(): void { root.toggle(); }
        function check(): void { root.check(); }
        function enable(): void { root.setEnabled(true); }
        function disable(): void { root.setEnabled(false); }
        function current(): string { return root.trackText; }
        function today(): string {
            return root.today.map(h => `${root.agoText(h.heardAt)}  ${h.title} - ${h.artist}`).join("\n");
        }
    }
}
