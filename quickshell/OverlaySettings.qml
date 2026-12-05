pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// [rice-recovery] Settings for the extras added on top of ii (Settings > Extras).
// Stored in ~/.config/illogical-impulse/overlay.json, separate from ii's
// config.json, so ii can never drop these keys. Same FileView + JsonAdapter
// pattern as ii's Config.qml. Read by: the bar (network meter, Glo router, media), Nearby music,
// Lyrics, the desktop cards, Battery care, the lock
// screen's face unlock, the visualizer (its own copy of this file) and
// wallpaper-rotate.sh (jq).
// Source of truth: ~/.local/share/ii-overlay/quickshell/OverlaySettings.qml
Singleton {
    id: root
    property alias options: adapter
    readonly property string filePath: Quickshell.env("HOME") + "/.config/illogical-impulse/overlay.json"

    Timer {
        id: writeTimer
        interval: 50
        onTriggered: view.writeAdapter()
    }

    FileView {
        id: view
        path: root.filePath
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeTimer.restart()
        onLoadFailed: error => {
            if (error == FileViewError.FileNotFound) writeAdapter();
        }

        JsonAdapter {
            id: adapter

            property JsonObject visualizer: JsonObject {
                property bool enable: true
                property bool emptyWorkspacesOnly: true
                property int heightPercent: 22
                property int opacityPercent: 50
                property int bars: 34
                property int onBattery: 1 // 0: off, 1: 30 fps, 2: 60 fps
            }
            property JsonObject wallpaperRotation: JsonObject {
                property bool enable: true
                property int intervalMinutes: 30
            }
            property JsonObject quotes: JsonObject {
                property bool enable: true
                property int changeWith: 0 // 0: each wallpaper change, 1: hourly, 2: daily
                property bool includeOther: true // also philosophers, writers, ... (kind "other")
                property bool showSource: false
                property int maxLength: 140
            }
            property JsonObject networkMeter: JsonObject {
                property bool enable: true
            }
            // Nearby music: keeps recognizing what's playing around you (NearbyMusic.qml, music/)
            property JsonObject nearbyMusic: JsonObject {
                property bool enable: false
                property string source: "input" // "input" (mic) | "monitor" (system sound)
                property int pauseInterval: 5 // seconds between checks (each is one Shazam request; min 3)
                property int idlePauseInterval: 30 // between checks once nothing's been recognized for a while
                                                   // (a sound starting still checks right away)
                property int clearAfterMisses: 2 // failed checks in a row before the song is cleared
                property int onBattery: 1 // 0: keep going, 1: pause below batteryThreshold, 2: pause whenever on battery
                property int batteryThreshold: 30
            }
            // Synced lyrics from lrclib.net for the playing or nearby song (Lyrics.qml)
            property JsonObject lyrics: JsonObject {
                property bool enable: true
                property bool inBar: false // current line replaces the title in the bar's media pill
                property real nearbyOffsetSeconds: 0 // nudge if lyrics for nearby songs run early/late
            }
            // Cards on the desktop (OverlayDesktop.qml). Positions are fractions of the screen; -1 = default spot.
            property JsonObject desktopCards: JsonObject {
                property bool nowPlaying: true
                property bool dev: true
                property real nowPlayingX: -1
                property real nowPlayingY: -1
                property real devX: -1
                property real devY: -1
                property int devRefreshMinutes: 15
            }
            // Battery care: stop charging early while plugged in (BatteryCare.qml, battery/)
            property JsonObject batteryCare: JsonObject {
                property int start: 75 // start charging below this %
                property int end: 80   // stop charging at this %
            }
            // Glo router pill in the bar (GloRouter.qml, glo/glo-router.sh)
            property JsonObject gloRouter: JsonObject {
                property bool enable: true
                property string balanceLabel: "Data Balance" // a saved glorouter USSD code (glorouter ussd list)
                property int statusIntervalSeconds: 60
                property int balanceIntervalMinutes: 30
            }
            property JsonObject lock: JsonObject {
                property bool faceUnlock: true
            }
            // Apps launched at login by ~/.local/share/ii-overlay/bin/autostart.sh
            // (called from ~/.config/hypr/custom/execs.lua). workspace 0 = wherever you are.
            property JsonObject autostart: JsonObject {
                property list<var> apps: [
                    { name: "Thunderbird", command: "thunderbird", workspace: 3, enable: true },
                    { name: "Bitwarden", command: "bitwarden-desktop", workspace: 0, enable: false },
                    { name: "Flameshot", command: "flameshot", workspace: 0, enable: false },
                    { name: "Windscribe", command: "/opt/windscribe/Windscribe --autostart", workspace: 0, enable: false }
                ]
            }
        }
    }
}
