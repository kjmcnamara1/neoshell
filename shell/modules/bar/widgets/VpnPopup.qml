pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import qs.components
import qs.config
import qs.services
import qs.theme

// Proton VPN. Rows: connection (Enter/T: disconnect, or connect fastest),
// Fastest, pinned targets, then countries. i or / filters; typing a city or a
// server name (CH#242) offers it too. Enter connects (or switches), P pins or
// unpins the selected target.
BarPopup {
    id: root

    property var countries: []
    property string query: ""
    readonly property string q: query.trim().toLowerCase()
    readonly property var rows: {
        const out = [
            {
                kind: "state"
            },
            {
                kind: "fastest",
                value: "",
                label: "Fastest server"
            }
        ];
        if (q === "")
            for (const f of [["--p2p", "Fastest P2P server"], ["--securecore", "Secure Core"], ["--tor", "Tor over VPN"], ["--random", "Random server"]])
                out.push({
                    kind: "feature",
                    value: f[0],
                    label: f[1]
                });
        const hit = s => q === "" || s.toLowerCase().includes(q);
        for (const p of Vpn.pins)
            if (hit(p.value))
                out.push(Object.assign({
                    pinned: true,
                    label: label(p)
                }, p));
        if (q !== "") {
            if (/#\d+$/.test(q))
                out.push({
                    kind: "server",
                    value: query.trim().toUpperCase(),
                    label: "Server " + query.trim().toUpperCase()
                });
            else
                out.push({
                    kind: "city",
                    value: query.trim(),
                    label: "City “" + query.trim() + "”"
                });
        }
        for (const c of countries)
            if (hit(c.name) || hit(c.code))
                out.push({
                    kind: "country",
                    value: c.code,
                    label: c.name
                });
        return out;
    }

    function label(t: var): string {
        if (t.label)
            return t.label;
        if (t.kind === "country") {
            const c = countries.find(c => c.code === t.value);
            return c ? c.name : t.value;
        }
        return t.kind === "feature" ? t.value : (t.kind === "city" ? "City " : "Server ") + t.value;
    }

    // Section a row is listed under; a divider and caption start each one.
    function group(r: var): string {
        return r.kind === "state" ? "" : r.pinned ? "PINNED" : r.kind === "fastest" || r.kind === "feature" ? "QUICK CONNECT" : r.kind === "country" ? "COUNTRIES" : "SEARCH";
    }

    function flag(code: string): string {
        return code.length === 2 ? String.fromCodePoint(0x1F1E6 + code.charCodeAt(0) - 65, 0x1F1E6 + code.charCodeAt(1) - 65) : "";
    }

    function activate(i: int): void {
        if (nav && nav.mode === "insert")
            nav.mode = "normal";
        const r = rows[i];
        if (!r)
            return;
        if (r.kind === "state")
            Vpn.connected ? Vpn.disconnect() : Vpn.connect(null);
        else
            Vpn.connect(r);
    }

    function key(name: string, count: int): bool {
        const r = rows[current];
        if (name === "toggle")
            Vpn.connected ? Vpn.disconnect() : Vpn.connect(null);
        else if (name === "pin" && r && r.kind !== "state")
            Vpn.togglePin(r);
        else if (name === "dismiss" && r && r.pinned)
            Vpn.togglePin(r);
        else
            return false;
        return true;
    }

    width: Theme.s(400)
    spacing: Theme.s(8)
    count: rows.length
    hasInput: true
    hints: [
        {
            action: "activate",
            label: "connect"
        },
        {
            action: "pin",
            label: "pin"
        },
        {
            action: "toggle",
            label: "on/off"
        },
        {
            action: "insert",
            label: "filter"
        },
        {
            action: "close",
            label: "close"
        }
    ]
    onQChanged: {
        const i = rows.findIndex(r => r.kind === "country");
        current = q === "" ? 0 : i >= 0 ? i : rows.length - 1;
    }

    // Bundled list first; the CLI's own list replaces it when it answers.
    FileView {
        path: Paths.shellDir + "/data/vpn-countries.json"
        onLoaded: if (root.countries.length === 0)
            root.countries = JSON.parse(text())
    }

    Process {
        running: Vpn.cli
        command: ["protonvpn", "countries", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = [];
                for (const line of text.split("\n")) {
                    const m = /^(\S.*?)\s{2,}([A-Z]{2})\s*$/.exec(line);
                    if (m)
                        list.push({
                            name: m[1],
                            code: m[2]
                        });
                }
                if (list.length > 0)
                    root.countries = list;
            }
        }
    }

    Rectangle {
        width: root.width
        height: Theme.s(34)
        radius: height / 2
        color: Qt.alpha(Theme.bg, 0.45)
        border.width: 1
        border.color: filter.activeFocus ? Theme.primary : Qt.alpha(Theme.fg, 0.12)

        VimTextField {
            id: filter

            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            verticalAlignment: TextInput.AlignVCenter
            nav: root.nav
            focus: root.nav !== null && root.nav.mode === "insert"
            color: Theme.fg
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            onTextChanged: root.query = text

            PopupText {
                anchors.verticalCenter: parent.verticalCenter
                visible: filter.text === ""
                text: "Country, city or server (CH#242)"
                color: Theme.muted
            }
        }
    }

    // Full popup width so the selection shading reaches the panel edges.
    ListView {
        id: list

        x: -Theme.popupPadding
        width: root.width + 2 * Theme.popupPadding
        height: Math.min(contentHeight, 420)
        clip: true
        model: root.rows
        currentIndex: root.current
        boundsBehavior: Flickable.StopAtBounds
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

        // ListView resets a delegate's x, so the padding is inside it.
        delegate: Item {
            id: rowItem

            required property var modelData
            required property int index
            readonly property string group: root.group(modelData)

            width: list.width
            height: rowCol.height

            Column {
                id: rowCol

                x: Theme.popupPadding
                width: parent.width - 2 * Theme.popupPadding

                PopupSection {
                    visible: rowItem.index > 0 && rowItem.group !== root.group(root.rows[rowItem.index - 1])
                    topPadding: 6
                    bottomPadding: 2
                    text: rowItem.group
                }

                PopupRow {
                    readonly property var modelData: rowItem.modelData

                    glyph: modelData.kind === "state" ? String.fromCodePoint(Vpn.connected ? 0xF0582 : 0xF099D) : modelData.kind === "fastest" || modelData.kind === "feature" ? String.fromCodePoint(modelData.value === "--tor" ? 0xF0A3C : modelData.value === "--securecore" ? 0xF0498 : modelData.value === "--p2p" ? 0xF0BE0 : modelData.value === "--random" ? 0xF049D : 0xF04C5) : modelData.kind === "country" ? root.flag(modelData.value) : String.fromCodePoint(modelData.kind === "server" ? 0xF048B : 0xF0F1D)
                    label: modelData.kind === "state" ? (Vpn.busy ? "Working…" : Vpn.connected ? Vpn.connection : "Disconnected") : modelData.label
                    detail: modelData.kind === "state" ? "" : modelData.pinned || Vpn.isPinned(modelData) ? "\u{F0403}" : ""
                    toggle: modelData.kind === "state" ? (Vpn.connected ? 1 : 0) : -1
                    selected: root.current === rowItem.index
                    onClicked: {
                        root.current = rowItem.index;
                        root.activate(rowItem.index);
                    }
                }
            }
        }
    }

    PopupText {
        visible: Vpn.error !== ""
        width: root.width
        wrapMode: Text.Wrap
        text: Vpn.error
        color: Theme.urgent
        size: -1
    }
}
