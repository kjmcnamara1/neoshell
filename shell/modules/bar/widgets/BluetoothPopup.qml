pragma ComponentBehavior: Bound

import QtQuick
import qs.theme
import Quickshell.Bluetooth

// Row 0 (or T) toggles the adapter. Then connected, paired and — while the
// popup is open, which scans — available devices. Enter: connect/disconnect
// a paired device, pair+trust+connect a new one. x/dd forgets a device.
BarPopup {
    id: root

    readonly property var adapter: widget ? widget.adapter : null
    readonly property var all: adapter ? adapter.devices.values : [] // qmllint disable missing-property
    readonly property var paired: all.filter(d => d.paired || d.bonded).sort((a, b) => (b.connected - a.connected) || a.name.localeCompare(b.name))
    readonly property var available: all.filter(d => !d.paired && !d.bonded && d.name && d.name !== d.address.replace(/:/g, "-"))
    readonly property var devices: paired.concat(available)

    function toggle(): void {
        if (adapter)
            adapter.enabled = !adapter.enabled;
    }

    function activate(i: int): void {
        if (!adapter)
            return;
        if (i === 0)
            return toggle();
        const d = devices[i - 1];
        if (!d || !adapter.enabled)
            return;
        if (d.connected)
            d.disconnect();
        else if (d.paired || d.bonded)
            d.connect();
        else {
            d.trusted = true;
            d.pair();
        }
    }

    function key(name: string, count: int): bool {
        const d = devices[current - 1];
        if (name === "toggle")
            toggle();
        else if (name === "dismiss" && d && (d.paired || d.bonded))
            d.forget();
        else
            return false;
        return true;
    }

    function glyphFor(d: var): int {
        const i = String(d.icon || "");
        return i.includes("headset") || i.includes("headphone") ? 0xF02CB : i.includes("audio") ? 0xF04C3 : i.includes("keyboard") ? 0xF030C : i.includes("mouse") ? 0xF037D : i.includes("phone") ? 0xF011C : i.includes("gaming") ? 0xF0297 : d.connected ? 0xF00B1 : 0xF00AF;
    }

    width: Theme.s(340)
    count: adapter ? 1 + devices.length : 0
    hints: {
        const d = devices[current - 1];
        const out = [];
        if (adapter && current === 0)
            out.push({
                action: "activate",
                label: "on/off"
            });
        else if (adapter && adapter.enabled && d)
            out.push({
                action: "activate",
                label: d.connected ? "disconnect" : d.paired || d.bonded ? "connect" : "pair"
            });
        if (adapter && current !== 0)
            out.push({
                action: "toggle",
                label: "on/off"
            });
        if (d && current !== 0 && (d.paired || d.bonded))
            out.push({
                action: "dismiss",
                label: "forget"
            });
        out.push({
            action: "close",
            label: "close"
        });
        return out;
    }

    // Scan while open (widget, hence adapter, arrives after creation).
    onAdapterChanged: if (adapter && adapter.enabled)
        adapter.discovering = true
    Component.onDestruction: if (adapter)
        adapter.discovering = false

    Connections {
        target: root.adapter

        function onEnabledChanged(): void {
            if (root.adapter.enabled)
                root.adapter.discovering = true;
        }
    }

    PopupHeader {
        glyph: String.fromCodePoint(root.adapter && root.adapter.enabled ? 0xF00AF : 0xF00B2)
        glyphColor: root.adapter && root.adapter.enabled ? Theme.primary : Theme.muted
        title: "Bluetooth"
        status: !root.adapter ? "No adapter" : !root.adapter.enabled ? "Off" : root.adapter.discovering ? "Scanning…" : root.paired.some(d => d.connected) ? "Connected" : "On"
        toggle: root.adapter !== null && root.adapter.enabled ? 1 : 0
        selected: root.current === 0
        onToggled: root.activate(0)
    }

    Repeater {
        model: root.devices

        Column {
            id: item

            required property BluetoothDevice modelData
            required property int index
            readonly property bool isPaired: modelData.paired || modelData.bonded

            width: root.width

            PopupSection {
                visible: item.index === 0 || (root.devices[item.index - 1].paired || root.devices[item.index - 1].bonded) !== item.isPaired
                first: item.index === 0
                text: item.isPaired ? "PAIRED" : "AVAILABLE"
            }

            PopupRow {
                glyph: String.fromCodePoint(root.glyphFor(item.modelData))
                label: item.modelData.name || item.modelData.address
                // qmllint disable unresolved-type
                detail: item.modelData.pairing ? "pairing…" : item.modelData.state === BluetoothDeviceState.Connecting ? "connecting…" : item.modelData.connected ? (item.modelData.batteryAvailable ? Math.round(item.modelData.battery * 100) + "%  " : "") + "connected" : ""
                active: item.modelData.connected
                dim: !root.adapter.enabled
                selected: root.current === item.index + 1
                onClicked: {
                    root.current = item.index + 1;
                    root.activate(item.index + 1);
                }
            }
        }
    }

    // After pairing, connect.
    Instantiator {
        model: root.available

        Connections {
            required property BluetoothDevice modelData

            target: modelData

            function onPairedChanged(): void {
                if (modelData.paired)
                    modelData.connect();
            }
        }
    }
}
