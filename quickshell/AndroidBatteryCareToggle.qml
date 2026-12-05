import qs
import qs.modules.common
import qs.modules.common.models.quickToggles
import qs.modules.common.widgets
import QtQuick
import Quickshell
import qs.services

// [rice-recovery] Source of truth: ~/.local/share/ii-overlay/quickshell/AndroidBatteryCareToggle.qml (apply/battery.sh)
AndroidQuickToggleButton {
    toggleModel: BatteryCareToggle {}
}
