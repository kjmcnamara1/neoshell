pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Bluetooth
import qs.theme

// Off / on / connected (with device count); hidden without an adapter. Click:
// toggle, paired and available devices (scans while open).
BarWidget {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter // qmllint disable unresolved-type
    readonly property bool on: adapter !== null && adapter.enabled
    readonly property int connected: adapter ? adapter.devices.values.filter(d => d.connected).length : 0 // qmllint disable missing-property

    shown: adapter !== null

    popup: Component {
        BluetoothPopup {}
    }

    BarText {
        glyph: true
        // bluetooth-off / bluetooth-connect / bluetooth
        text: String.fromCodePoint(!root.on ? 0xF00B2 : root.connected > 0 ? 0xF00B1 : 0xF00AF)
        color: !root.on ? Theme.muted : root.connected > 0 ? Theme.primary : Theme.fg
    }

    BarText {
        visible: root.connected > 1
        text: root.connected
        color: Theme.primary
    }
}
