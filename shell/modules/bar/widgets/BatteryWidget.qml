import QtQuick
import Quickshell.Services.UPower
import qs.config
import qs.theme
import "battery.js" as B

// Laptop battery: level glyph only (percent is in the popup), warn/urgent colours at `[bar]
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
        text: B.glyph(root.pct, root.charging)
        color: root.levelColor
    }
}
