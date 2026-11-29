import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common

// [rice-recovery] Quick toggle model for Battery care (BatteryCare.qml).
// Source of truth: ~/.local/share/ii-overlay/quickshell/BatteryCareToggle.qml (apply-battery.sh)
QuickToggleModel {
    name: Translation.tr("Battery care")
    available: BatteryCare.supported
    toggled: BatteryCare.on
    icon: BatteryCare.on ? "battery_charging_80" : "battery_charging_full"
    statusText: {
        if (!BatteryCare.writable) return Translation.tr("Needs setup");
        if (BatteryCare.on) return Translation.tr("Stops at %1%").arg(BatteryCare.currentEnd);
        return Translation.tr("Charges to 100%");
    }
    tooltipText: Translation.tr("Battery care | Stop charging at %1% while plugged in").arg(BatteryCare.end)

    mainAction: () => {
        BatteryCare.toggle()
    }
}
