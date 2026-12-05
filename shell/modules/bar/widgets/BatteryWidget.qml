import QtQuick
import Quickshell.Services.UPower
import qs.config
import qs.theme

// Laptop battery: level glyph + percent, warn/urgent colours at `[bar]
// batteryWarn/batteryUrgent` (%), accent while charging. Hidden without a
// battery. Click: details and power profiles.
BarWidget {
    id: root

    readonly property var dev: UPower.displayDevice
    readonly property bool present: dev !== null && dev.ready && dev.isLaptopBattery && dev.isPresent
    readonly property real pct: present ? dev.percentage * 100 : 0
    readonly property bool charging: present && (dev.state === UPowerDeviceState.Charging || dev.state === UPowerDeviceState.PendingCharge || dev.state === UPowerDeviceState.FullyCharged)
    readonly property color levelColor: charging ? Theme.primary : pct <= Config.get("bar.batteryUrgent", 10) ? Theme.urgent : pct <= Config.get("bar.batteryWarn", 25) ? Theme.warn : Theme.fg

    shown: present

    popup: Component {
        BatteryPopup {}
    }

    BarText {
        glyph: true
        // battery-10..100 (F007A..F0079 step), charging variants F089C..F0085
        text: {
            const step = Math.min(9, Math.floor(root.pct / 10));
            if (root.charging)
                return String.fromCodePoint([0xF089C, 0xF0086, 0xF0087, 0xF0088, 0xF089D, 0xF0089, 0xF089E, 0xF008A, 0xF008B, 0xF0085][step]);
            return String.fromCodePoint(root.pct >= 98 ? 0xF0079 : [0xF007A, 0xF007B, 0xF007C, 0xF007D, 0xF007E, 0xF007F, 0xF0080, 0xF0081, 0xF0082, 0xF0079][step]);
        }
        color: root.levelColor
    }

    BarText {
        text: Math.round(root.pct) + "%"
        color: root.levelColor
    }
}
