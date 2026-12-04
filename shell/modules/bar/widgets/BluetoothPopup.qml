pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Bluetooth

// Item 0 toggles the adapter; then paired devices (Enter connects/disconnects).
BarPopup {
    id: root

    readonly property var adapter: widget ? widget.adapter : null
    readonly property var devices: adapter ? adapter.devices.values.filter(d => d.paired || d.bonded).sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name)) : []

    function activate(i: int): void {
        if (!adapter)
            return;
        if (i === 0) {
            adapter.enabled = !adapter.enabled;
            return;
        }
        const d = devices[i - 1];
        if (!d || !adapter.enabled)
            return;
        if (d.connected)
            d.disconnect();
        else
            d.connect();
    }

    count: adapter ? 1 + devices.length : 0

    PopupRow {
        glyph: String.fromCodePoint(root.adapter && root.adapter.enabled ? 0xF00AF : 0xF00B2)
        label: "Bluetooth"
        detail: root.adapter && root.adapter.enabled ? "on" : "off"
        active: root.adapter !== null && root.adapter.enabled
        selected: root.current === 0
        onClicked: root.activate(0)
    }

    Repeater {
        model: root.devices

        PopupRow {
            required property BluetoothDevice modelData
            required property int index

            glyph: String.fromCodePoint(modelData.connected ? 0xF00B1 : 0xF00AF)
            label: modelData.name || modelData.address
            detail: modelData.connected ? (modelData.batteryAvailable ? Math.round(modelData.battery * 100) + "%  " : "") + "connected" : ""
            active: modelData.connected
            dim: !root.adapter.enabled
            selected: root.current === index + 1
            onClicked: root.activate(index + 1)
        }
    }
}
