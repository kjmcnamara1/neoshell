pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.theme

// Row 0 (or T) turns Tailscale on/off. Then this machine and every online
// device: Enter opens its copy actions (hostname, full name, IPv4, IPv6),
// Enter on one copies it. y copies the selected device's IPv4.
BarPopup {
    id: root

    property string expanded: "" // full name of the device showing its actions
    property string copied: ""
    readonly property var devices: Tailscale.running ? [Tailscale.self].concat(Tailscale.peers.filter(p => p.online)).filter(d => d) : []
    readonly property var rows: {
        const out = [
            {
                kind: "toggle"
            }
        ];
        for (const d of devices) {
            out.push({
                kind: "device",
                d: d
            });
            if (d.name === expanded)
                for (const a of [["hostname", d.host], ["full name", d.name], ["IPv4", d.ip4], ["IPv6", d.ip6]])
                    if (a[1])
                        out.push({
                            kind: "copy",
                            label: a[0],
                            value: a[1]
                        });
        }
        return out;
    }

    function copy(v: string): void {
        Quickshell.clipboardText = v;
        copied = "Copied " + v;
    }

    function activate(i: int): void {
        const r = rows[i];
        if (!r)
            return;
        if (r.kind === "toggle")
            Tailscale.setUp(!Tailscale.running);
        else if (r.kind === "device")
            expanded = expanded === r.d.name ? "" : r.d.name;
        else
            copy(r.value);
    }

    function key(name: string, count: int): bool {
        const r = rows[current];
        if (name === "toggle")
            Tailscale.setUp(!Tailscale.running);
        else if (name === "yank" && r && r.kind === "device")
            copy(r.d.ip4);
        else if (name === "right" && r && r.kind === "device" && expanded !== r.d.name)
            expanded = r.d.name;
        else if (name === "left" && expanded !== "")
            expanded = "";
        else
            return false;
        return true;
    }

    width: 420
    count: rows.length
    hints: [
        {
            action: "activate",
            label: "actions / copy"
        },
        {
            action: "yank",
            label: "copy IPv4"
        },
        {
            action: "toggle",
            label: "on/off"
        },
        {
            action: "close",
            label: "close"
        }
    ]
    Component.onCompleted: {
        Tailscale.fast = true;
        Tailscale.refresh();
    }
    Component.onDestruction: Tailscale.fast = false

    Repeater {
        model: root.rows

        Column {
            id: item

            required property var modelData
            required property int index

            width: root.width

            PopupText {
                visible: item.modelData.kind === "device" && item.index === 1
                text: "DEVICES ONLINE  " + root.devices.length
                size: -2
                color: Theme.muted
                topPadding: 6
            }

            PopupRow {
                x: item.modelData.kind === "copy" ? 24 : 0
                width: parent.width - x
                glyph: String.fromCodePoint(item.modelData.kind === "toggle" ? 0xF0484 : item.modelData.kind === "copy" ? 0xF018F : item.modelData.d.os === "iOS" || item.modelData.d.os === "android" ? 0xF011C : item.modelData.d.os === "windows" ? 0xF05B3 : item.modelData.d.os === "macOS" ? 0xF0035 : 0xF0379)
                label: item.modelData.kind === "toggle" ? "Tailscale" + (Tailscale.tailnet ? "  ·  " + Tailscale.tailnet : "") : item.modelData.kind === "copy" ? "Copy " + item.modelData.label : item.modelData.d.short + (Tailscale.self && item.modelData.d.name === Tailscale.self.name ? "  (this device)" : "")
                detail: item.modelData.kind === "toggle" ? (Tailscale.running ? "on" : "off") : item.modelData.kind === "copy" ? item.modelData.value : item.modelData.d.ip4
                active: item.modelData.kind === "toggle" ? Tailscale.running : item.modelData.kind === "device" && item.modelData.d.exitNode
                selected: root.current === item.index
                onClicked: {
                    root.current = item.index;
                    root.activate(item.index);
                }
            }
        }
    }

    PopupText {
        visible: text !== ""
        width: root.width
        wrapMode: Text.Wrap
        text: Tailscale.error || root.copied
        color: Tailscale.error ? Theme.urgent : Theme.muted
        size: -1
    }
}
