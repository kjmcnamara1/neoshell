pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Networking
import qs.theme

// Connection type: ethernet, Wi-Fi by signal strength, Wi-Fi with no
// connection, or offline. Click: details, interfaces, Wi-Fi, speed test, QR.
BarWidget {
    id: root

    readonly property var devices: Networking.devices.values // qmllint disable missing-property
    readonly property var wired: devices.find(d => d.type === DeviceType.Wired && d.connected) ?? null
    readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var wifiNet: wifi ? wifi.networks.values.find(n => n.connected) ?? null : null

    function strengthGlyph(s: real): int {
        return s > 0.75 ? 0xF0928 : s > 0.5 ? 0xF0925 : s > 0.25 ? 0xF0922 : 0xF091F;
    }

    popup: Component {
        NetworkPopup {}
    }

    BarText {
        glyph: true
        // ethernet / wifi-strength / wifi-off / network-off
        text: String.fromCodePoint(root.wired ? 0xF0200 : root.wifiNet ? root.strengthGlyph(root.wifiNet.signalStrength) : root.wifi && Networking.wifiEnabled ? 0xF092F : root.wifi ? 0xF092E : 0xF0319)
        color: root.wired || root.wifiNet ? Theme.fg : Theme.muted
    }
}
