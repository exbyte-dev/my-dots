import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common

// [rice-recovery] Quick toggle model for Nearby music (NearbyMusic.qml).
// Source of truth: ~/.local/share/ii-overlay/quickshell/NearbyMusicToggle.qml (apply/music.sh)
QuickToggleModel {
    name: Translation.tr("Nearby music")
    toggled: NearbyMusic.enabled
    icon: NearbyMusic.hasTrack ? "graphic_eq" : "hearing"
    statusText: {
        if (!toggled) return Translation.tr("Off");
        if (NearbyMusic.batteryPaused) return Translation.tr("Paused on battery");
        if (NearbyMusic.errored) return Translation.tr("Mic unavailable");
        if (NearbyMusic.hasTrack) return NearbyMusic.trackText;
        return Translation.tr("Listening...");
    }
    tooltipText: Translation.tr("Nearby music | Keeps checking what's playing around you")

    mainAction: () => {
        NearbyMusic.toggle()
    }
}
