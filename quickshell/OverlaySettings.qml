pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// [rice-recovery] Settings for the extras added on top of ii (Settings > Extras).
// Stored in ~/.config/illogical-impulse/overlay.json, separate from ii's
// config.json, so ii can never drop these keys. Same FileView + JsonAdapter
// pattern as ii's Config.qml. Read by: the bar's network meter, the lock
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
            property JsonObject lock: JsonObject {
                property bool faceUnlock: true
            }
        }
    }
}
