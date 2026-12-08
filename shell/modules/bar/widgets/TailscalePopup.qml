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
        const out = [];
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
        if (r.kind === "device")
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

    width: Theme.s(380)
    headerIds: ["toggle"]
    headerLabels: ({
            toggle: "on/off"
        })
    function headerActivate(id: string): void {
        Tailscale.setUp(!Tailscale.running);
    }
    count: rows.length
    hints: {
        const r = rows[current];
        const out = [];
        if (r)
            out.push({
                action: "activate",
                label: r.kind === "copy" ? "copy" : expanded === r.d.name ? "close actions" : "actions"
            });
        if (r && r.kind === "device")
            out.push({
                action: "yank",
                label: "copy IPv4"
            });
        out.push({
            action: "toggle",
            label: Tailscale.running ? "turn off" : "turn on"
        }, {
            action: "close",
            label: "close"
        });
        return out;
    }
    Component.onCompleted: {
        Tailscale.fast = true;
        Tailscale.refresh();
    }
    Component.onDestruction: Tailscale.fast = false

    PopupHeader {
        title: "Tailscale"
        status: Tailscale.running ? Tailscale.tailnet || "Connected" : "Off"
        toggle: Tailscale.running ? 1 : 0
        selected: root.hid === "toggle"
        onToggled: Tailscale.setUp(!Tailscale.running)

        icon: TailscaleMark {
            dot: Theme.s(8)
        }
    }

    Repeater {
        model: root.rows

        Column {
            id: item

            required property var modelData
            required property int index

            width: root.width

            PopupSection {
                visible: item.index === 0
                first: true
                text: "MACHINES  " + root.devices.length
            }

            PopupRow {
                indent: item.modelData.kind === "copy" ? 24 : 0
                glyph: String.fromCodePoint(item.modelData.kind === "copy" ? 0xF018F : item.modelData.d.os === "iOS" || item.modelData.d.os === "android" ? 0xF011C : item.modelData.d.os === "windows" ? 0xF05B3 : item.modelData.d.os === "macOS" ? 0xF0035 : 0xF0379)
                label: item.modelData.kind === "copy" ? "Copy " + item.modelData.label : item.modelData.d.short + (Tailscale.self && item.modelData.d.name === Tailscale.self.name ? "  (this device)" : "")
                detail: item.modelData.kind === "copy" ? item.modelData.value : item.modelData.d.ip4
                active: item.modelData.kind === "device" && item.modelData.d.exitNode
                chevron: item.modelData.kind === "device"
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
