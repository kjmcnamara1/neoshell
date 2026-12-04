pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Bluetooth
import qs.theme

// Adapter on/off + number of connected devices; hidden without an adapter.
BarWidget {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter // qmllint disable unresolved-type
    readonly property bool on: adapter !== null && adapter.enabled
    readonly property int connected: adapter ? adapter.devices.values.filter(d => d.connected).length : 0

    shown: adapter !== null

    popup: Component {
        BluetoothPopup {
            widget: root
        }
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(!root.on ? 0xF00B2 : root.connected > 0 ? 0xF00B1 : 0xF00AF)
        color: root.on ? Theme.fg : Theme.muted
    }

    BarText {
        visible: root.connected > 0
        text: root.connected
    }
}
