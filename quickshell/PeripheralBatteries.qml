pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Services.UPower

// [rice-recovery] Mouse / keyboard / headset batteries for ii's battery popup (BatteryPopup.qml).
// Logitech (hidpp) mice only report a coarse level, so the kernel's capacity_level wins over the
// percentage when it's there.
// Source of truth: ~/.local/share/ii-overlay/quickshell/PeripheralBatteries.qml (apply/battery.sh)
ColumnLayout {
    id: root
    spacing: 4
    readonly property var devices: UPower.devices.values.filter(d => d && !d.isLaptopBattery
        && d.type !== UPowerDeviceType.LinePower && d.type !== UPowerDeviceType.Battery && d.isPresent)
    visible: devices.length > 0

    function iconFor(type) {
        switch (type) {
        case UPowerDeviceType.Mouse: return "mouse";
        case UPowerDeviceType.Keyboard: return "keyboard";
        case UPowerDeviceType.Headset:
        case UPowerDeviceType.Headphones: return "headphones";
        case UPowerDeviceType.Phone: return "smartphone";
        case UPowerDeviceType.GamingInput: return "sports_esports";
        case UPowerDeviceType.Tablet:
        case UPowerDeviceType.Pen: return "stylus";
        default: return "battery_full";
        }
    }

    Repeater {
        model: root.devices
        delegate: StyledPopupValueRow {
            id: row
            required property var modelData
            readonly property string level: levelFile.text().trim()
            readonly property bool coarse: level !== "" && level !== "Unknown"
            icon: root.iconFor(modelData.type)
            label: `${modelData.model || Translation.tr("Device")}:`
            value: coarse ? level : `${Math.round(modelData.percentage * 100)}%`

            FileView {
                id: levelFile
                path: row.modelData.nativePath ? `/sys/class/power_supply/${row.modelData.nativePath}/capacity_level` : ""
                printErrors: false
            }
            Timer { // the kernel doesn't notify on this file; peek now and then
                interval: 60000
                running: true
                repeat: true
                onTriggered: levelFile.reload()
            }
        }
    }
}
