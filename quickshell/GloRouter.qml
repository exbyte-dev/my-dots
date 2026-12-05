pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

// [rice-recovery] Glo router (Huawei B311) state for the bar pill: data balance, network mode,
// current network and signal. The balance is the personal line's (the router runs on data shared
// from it), read off the phone through KDE Connect by glo/glo-phone.py; when the phone isn't
// around it falls back to a saved glorouter USSD code on the router.
// Talks to the router through ~/.local/share/ii-overlay/glo/glo-router.sh (glorouter's client).
// Commands run one at a time: the router's session tokens don't like parallel requests.
// Settings: OverlaySettings.options.gloRouter (Settings > Extras > Bar).
// Source of truth: ~/.local/share/ii-overlay/quickshell/GloRouter.qml
// (installed into ii by ~/.local/share/ii-overlay/apply/glo.sh).
Singleton {
    id: root

    readonly property var options: OverlaySettings.options.gloRouter
    readonly property bool enabled: options?.enable ?? true
    readonly property string helperDir: Quickshell.env("HOME") + "/.local/share/ii-overlay/glo"
    readonly property string balanceLabel: options?.balanceLabel || "Data Balance"

    readonly property var modes: [
        { id: "auto", label: "Auto" },
        { id: "4g", label: "4G" },
        { id: "4g3g", label: "4G/3G" },
        { id: "3g", label: "3G" },
        { id: "2g", label: "2G" }
    ]
    function modeLabel(id) {
        const m = root.modes.find(m => m.id === id);
        return m ? m.label : (id ?? "");
    }

    // Router status
    property bool reachable: false
    property string mode: ""        // auto | 4g | 4g3g | 3g | 2g
    property string network: ""     // 4G, 4G+, 3G, 2G, No service
    property string networkLong: "" // LTE, DC-HSPA+, ...
    property string provider: ""
    property int signal: 0
    property int maxSignal: 5
    property bool connected: false
    property string error: ""
    property int statusFailures: 0 // in a row; one hiccup (busy dashboard) shouldn't hide the pill

    // Data balance
    property bool balanceKnown: false
    property string balance: ""     // "2.1 GB" or "" when the message has no amount
    property bool noPlan: false
    property string expires: ""
    property string balanceText: "" // the carrier's full message
    property double balanceAt: 0    // when the carrier said it (the phone's reply can be older than the check)
    property string balanceError: ""
    property string balanceSource: "" // phone | router
    property bool balancePending: false // asked Glo again by SMS, answer not in yet
    property double balanceRequestedAt: 0 // when the phone last texted INFO
    property string phoneError: ""  // why the phone couldn't be used (e.g. not connected)

    // Activity
    property string activeAction: "" // status | balance | set
    property var activeArgs: []
    property string switchingTo: ""
    property var queue: []
    readonly property bool checkingBalance: activeAction === "balance" || queue.some(a => a[0] === "balance")
    // "Ask Glo now" queued or running
    readonly property bool askingGlo: activeArgs[2] === "--force" || queue.some(a => a[2] === "--force")
    // A line for the popup about the phone side
    readonly property string askStatus: {
        if (root.askingGlo) return "";
        if (root.phoneError) return root.phoneError;
        if (root.balancePending) return Translation.tr("Waiting for Glo…");
        return "";
    }

    // "2.1 GB", "No plan", or a placeholder while the first check runs
    readonly property string balanceShort: noPlan ? Translation.tr("No plan") : (balance || (balanceKnown ? "?" : "…"))
    // The mode, plus the network you're actually on when the mode allows several
    readonly property string modeShort: {
        const label = root.modeLabel(root.mode);
        if (root.switchingTo) return root.modeLabel(root.switchingTo) + "…";
        if (!root.network || label === root.network) return label;
        return `${label} (${root.network})`;
    }

    // Ticks so "x min ago" stays current
    property double now: Date.now()

    function agoText(ms) {
        if (!ms) return "";
        const mins = Math.floor((root.now - ms) / 60000);
        if (mins < 1) return Translation.tr("just now");
        if (mins < 60) return Translation.tr("%1 min ago").arg(mins);
        return Translation.tr("%1 h ago").arg(Math.floor(mins / 60));
    }

    function refresh() { // a click on the pill: re-read (Glo is only texted when its answer is hours old)
        root.enqueue(["status"]);
        root.enqueue(["balance", root.balanceLabel]);
    }
    function forceBalance() { // "Ask Glo now": text INFO from the phone right away
        root.enqueue(["balance", root.balanceLabel, "--force"]);
    }
    function refreshStatus() {
        root.enqueue(["status"]);
    }
    function setMode(id) {
        if (!root.reachable || id === root.mode || root.switchingTo !== "") return;
        root.switchingTo = id;
        root.enqueue(["set", id]);
    }

    function enqueue(args) {
        const key = args.join(" ");
        if (root.queue.some(a => a.join(" ") === key)) return;
        root.queue = root.queue.concat([args]);
        root.next();
    }
    function next() {
        if (proc.running || root.queue.length === 0 || !root.enabled) return;
        const args = root.queue[0];
        root.queue = root.queue.slice(1);
        root.activeAction = args[0];
        root.activeArgs = args;
        proc.pending = 2;
        proc.output = "";
        proc.command = ["timeout", "45", `${root.helperDir}/glo-router.sh`].concat(args);
        proc.running = true;
    }

    function handle(action, text) {
        let r;
        try {
            r = JSON.parse(text.trim().split("\n").pop());
        } catch (e) {
            r = { ok: false, error: text.trim() || Translation.tr("No answer from the router") };
        }

        if (action === "status" || action === "set") {
            if (r.ok) {
                root.reachable = true;
                root.statusFailures = 0;
                root.error = "";
                root.mode = r.mode ?? "";
                root.network = r.network ?? "";
                root.networkLong = r.networkLong ?? "";
                root.provider = r.provider ?? "";
                root.signal = r.signal ?? 0;
                root.maxSignal = r.maxSignal || 5;
                root.connected = r.connected ?? false;
            } else if (action === "status") {
                // Hide only when the router is really gone (e.g. another Wi-Fi) or it keeps failing
                root.statusFailures += 1;
                if (r.offline || root.statusFailures >= 3) root.reachable = false;
                root.error = r.error ?? "";
            } else {
                root.error = r.error ?? "";
                Quickshell.execDetached(["notify-send", Translation.tr("Glo router"),
                    Translation.tr("Couldn't switch the network mode: %1").arg(root.error), "-a", "Shell"]);
            }
            if (action === "set") {
                root.switchingTo = "";
                followUp.count = 0; // the router takes a few seconds to land on the new network
                followUp.restart();
            }
        } else if (action === "balance") {
            if (r.ok) {
                root.balanceKnown = true;
                root.balance = r.amount ?? "";
                root.noPlan = r.noPlan ?? false;
                root.expires = r.expires ?? "";
                root.balanceText = r.text ?? "";
                root.balanceAt = r.at ? r.at * 1000 : Date.now();
                root.balanceSource = r.source ?? "";
                root.balancePending = r.pending ?? false;
                root.balanceRequestedAt = (r.requestedAt ?? 0) * 1000;
                root.phoneError = r.phoneError ?? "";
                root.now = Date.now();
                root.balanceError = "";
                balanceRetry.stop();
                if (!root.balancePending) {
                    phoneFollowUp.stop();
                } else if (r.sent || !phoneFollowUp.running) { // watch for Glo's answer
                    phoneFollowUp.count = 0;
                    phoneFollowUp.restart();
                }
            } else {
                root.balanceError = r.error ?? "";
                root.phoneError = r.phoneError ?? "";
                balanceRetry.restart(); // e.g. the router's single admin session is busy: try again soon
            }
        }
    }

    onReachableChanged: if (root.reachable && !root.balanceKnown) root.enqueue(["balance", root.balanceLabel])
    onEnabledChanged: {
        if (!root.enabled) {
            root.queue = [];
            proc.running = false;
        }
    }

    Process {
        id: proc
        // stdout and exit arrive as separate signals; handle the result once both are in
        property int pending: 0
        property string output: ""
        workingDirectory: root.helperDir // glorouter also reads ./.env, so keep it out of random folders
        stdout: StdioCollector {
            onStreamFinished: {
                proc.output = this.text;
                proc.settle();
            }
        }
        onExited: (exitCode, exitStatus) => proc.settle()
        function settle() {
            pending -= 1;
            if (pending !== 0) return;
            const action = root.activeAction;
            root.activeAction = "";
            root.activeArgs = [];
            if (action === "set" && !root.enabled) root.switchingTo = "";
            if (root.enabled) root.handle(action, output);
            Qt.callLater(root.next);
        }
    }

    Timer { // status (mode, network, signal)
        interval: Math.max(15, root.options?.statusIntervalSeconds ?? 60) * 1000
        running: root.enabled
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshStatus()
    }

    Timer { // data balance, only while the router is around
        interval: Math.max(5, root.options?.balanceIntervalMinutes ?? 30) * 60000
        running: root.enabled && root.reachable
        repeat: true
        onTriggered: root.enqueue(["balance", root.balanceLabel])
    }

    Timer { // retry a failed balance check
        id: balanceRetry
        interval: 5 * 60000
        onTriggered: if (root.enabled && root.reachable) root.enqueue(["balance", root.balanceLabel])
    }

    Timer { // Glo answers the phone's INFO text quickly: re-read every 10 s until the answer is in
        id: phoneFollowUp
        property int count: 0
        interval: 10000
        repeat: true
        onTriggered: {
            if (root.enabled) root.enqueue(["balance", root.balanceLabel]);
            if (++count >= 18) stop(); // give up after ~3 min
        }
    }

    Timer { // re-check a few times after switching modes
        id: followUp
        property int count: 0
        interval: 6000
        repeat: true
        onTriggered: {
            root.refreshStatus();
            if (++count >= 3) stop();
        }
    }

    Timer {
        running: root.balanceKnown
        repeat: true
        interval: 30000
        onTriggered: root.now = Date.now()
    }

    // qs -p ~/.config/quickshell/ii ipc call gloRouter refresh | setMode 4g | summary
    IpcHandler {
        target: "gloRouter"

        function refresh(): void { root.refresh(); }
        function askGlo(): void { root.forceBalance(); }
        function setMode(mode: string): void { root.setMode(mode); }
        function summary(): string {
            return JSON.stringify({
                reachable: root.reachable, mode: root.mode, network: root.network, networkLong: root.networkLong,
                signal: root.signal, connected: root.connected, balance: root.balanceShort, expires: root.expires,
                balanceChecked: root.agoText(root.balanceAt), balanceSource: root.balanceSource,
                balancePending: root.balancePending, askStatus: root.askStatus,
                busy: root.activeAction, error: root.error || root.balanceError
            });
        }
    }
}
