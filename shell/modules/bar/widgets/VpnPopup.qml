pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import qs.components
import qs.config
import qs.services
import qs.theme
import "vpntree.js" as T

// Proton VPN. Header: state and the on/off switch (T). Then quick-connect
// icons (fastest, P2P, Secure Core, Tor, random), the pinned targets as a
// grid and the server tree: countries > cities > servers, l expands, h
// collapses, Enter connects to the selected node (a country or city: its
// fastest server). / opens the filter (country, city or server name; matches
// open their parents), Ctrl+d/u scroll the tree, P pins or unpins.
BarPopup {
    id: root

    readonly property var quick: [
        {
            kind: "fastest",
            value: "",
            label: "Fastest server",
            glyph: 0xF04C5
        },
        {
            kind: "feature",
            value: "--p2p",
            label: "Fastest P2P server",
            glyph: 0xF0BE0
        },
        {
            kind: "feature",
            value: "--securecore",
            label: "Secure Core",
            glyph: 0xF0498
        },
        {
            kind: "feature",
            value: "--tor",
            label: "Tor over VPN",
            glyph: 0xF0A3C
        },
        {
            kind: "feature",
            value: "--random",
            label: "Random server",
            glyph: 0xF049D
        }
    ]
    readonly property int pinCols: 3
    readonly property int nQuick: quick.length
    readonly property int nPins: Vpn.pins.length
    readonly property int listStart: nQuick + nPins
    property var countries: []
    property bool searching: false
    property string query: ""
    readonly property string q: query.trim().toLowerCase()
    // Manual expand/collapse by node key; a missing key follows the filter.
    property var openNodes: ({})
    readonly property var rows: buildRows()
    readonly property var row: rows[current - listStart] ?? null
    readonly property string section: current < nQuick ? "quick" : current < listStart ? "pin" : "list"
    readonly property var pin: section === "pin" ? Vpn.pins[current - nQuick] : null
    property string selKey: "" // the selection follows its row across rebuilds

    function buildRows(): var {
        return T.rows(countries, q, openNodes);
    }

    function target(r: var): var {
        return {
            kind: r.kind,
            value: r.value,
            label: r.label
        };
    }

    function flag(code: string): string {
        return code.length === 2 ? String.fromCodePoint(0x1F1E6 + code.charCodeAt(0) - 65, 0x1F1E6 + code.charCodeAt(1) - 65) : "";
    }

    function pinGlyph(p: var): string {
        return p.kind === "country" ? flag(p.value) : String.fromCodePoint(p.kind === "server" ? 0xF048B : 0xF0F1D);
    }

    // The tree row (or pin) is the connected server, by NetworkManager's name.
    function connectedTo(kind: string, value: string): bool {
        return Vpn.connected && kind === "server" && Vpn.connection.endsWith(value);
    }

    function setOpen(r: var, on: bool): void {
        const o = Object.assign({}, openNodes);
        o[r.key] = on;
        openNodes = o;
    }

    function selectRow(key: string): void {
        const i = rows.findIndex(r => r.key === key);
        if (i >= 0)
            current = listStart + i;
    }

    function activate(i: int): void {
        if (nav && nav.mode === "insert")
            nav.mode = "normal";
        if (i < nQuick)
            Vpn.connect(quick[i]);
        else if (i < listStart)
            Vpn.connect(Vpn.pins[i - nQuick]);
        else if (rows[i - listStart])
            Vpn.connect(target(rows[i - listStart]));
    }

    function down(): void {
        if (section === "quick")
            current = nPins > 0 ? nQuick + Math.min(nPins - 1, Math.floor(current * pinCols / nQuick)) : rows.length > 0 ? listStart : current;
        else if (section === "pin")
            current = current - nQuick + pinCols < nPins ? current + pinCols : rows.length > 0 ? listStart : current;
        else
            current = Math.min(count - 1, current + 1);
    }

    function up(): void {
        if (section === "list")
            current = current > listStart ? current - 1 : nPins > 0 ? listStart - 1 : 0;
        else if (section === "pin")
            current = current - nQuick >= pinCols ? current - pinCols : Math.min(nQuick - 1, Math.floor((current - nQuick) % pinCols * nQuick / pinCols));
    }

    function side(delta: int): void {
        if (section === "quick")
            current = Math.max(0, Math.min(nQuick - 1, current + delta));
        else if (section === "pin")
            current = Math.max(nQuick, Math.min(listStart - 1, current + delta));
        else if (row) {
            if (delta > 0) {
                if (row.expandable && !row.open)
                    setOpen(row, true);
                else if (row.open)
                    current = Math.min(count - 1, current + 1);
            } else if (row.open) {
                setOpen(row, false);
            } else if (row.parent) {
                selectRow(row.parent);
            }
        }
    }

    function key(name: string, times: int): bool {
        const n = Math.max(1, times);
        if (name === "insert") {
            searching = true;
            nav.mode = "insert";
            filterField.forceActiveFocus();
        } else if (name === "activate" && nav.mode === "insert") {
            nav.mode = "normal";
        } else if (name === "down" || name === "up") {
            for (let k = 0; k < n; k++)
                name === "down" ? down() : up();
        } else if (name === "left" || name === "right") {
            for (let k = 0; k < n; k++)
                side(name === "right" ? 1 : -1);
        } else if (name === "half_down" || name === "half_up") {
            current = section === "list" ? Math.max(listStart, Math.min(count - 1, current + (name === "half_down" ? 10 : -10))) : rows.length > 0 ? listStart : current;
        } else if (name === "first") {
            current = 0;
        } else if (name === "last") {
            current = count - 1;
        } else if (name === "toggle") {
            Vpn.connected ? Vpn.disconnect() : Vpn.connect(null);
        } else if (name === "pin" && row) {
            Vpn.togglePin(target(row));
        } else if (name === "dismiss" && pin) {
            Vpn.togglePin(pin);
        } else {
            return false;
        }
        return true;
    }

    width: Theme.s(360)
    headerIds: ["toggle"]
    headerLabels: ({
            toggle: "connect / disconnect"
        })
    function headerActivate(id: string): void {
        Vpn.connected ? Vpn.disconnect() : Vpn.connect(null);
    }
    spacing: Theme.s(8)
    count: nQuick + nPins + rows.length
    hasInput: searching
    hints: {
        const out = [
            {
                action: "down",
                label: "move"
            },
            {
                action: "activate",
                label: "connect"
            }
        ];
        if (section === "list" && row && row.expandable)
            out.push({
                action: "right",
                label: "expand"
            });
        if (section === "list" && row && (row.open || row.parent))
            out.push({
                action: "left",
                label: "collapse"
            });
        if (section === "list")
            out.push({
                action: "half_down",
                label: "scroll"
            });
        if (section === "list" && row)
            out.push({
                action: "pin",
                label: Vpn.isPinned(target(row)) ? "unpin" : "pin"
            });
        if (pin)
            out.push({
                action: "dismiss",
                label: "unpin"
            });
        out.push({
            action: "toggle",
            label: Vpn.connected ? "disconnect" : "connect fastest"
        }, {
            action: "insert",
            label: "filter"
        }, {
            action: "close",
            label: "close"
        });
        return out;
    }
    onQChanged: {
        const i = rows.findIndex(r => r.kind === "country");
        if (q !== "" && searching)
            current = i >= 0 ? listStart + i : Math.max(0, count - 1);
    }
    onCurrentChanged: selKey = section === "list" && row ? row.key : ""
    onRowsChanged: {
        if (section === "list" && selKey !== "")
            selectRow(selKey);
    }

    // Bundled country list first (no cities); the CLI's own cache replaces it.
    FileView {
        path: Paths.shellDir + "/data/vpn-countries.json"
        onLoaded: if (root.countries.length === 0)
            root.countries = JSON.parse(text()).map(c => ({
                        code: c.code,
                        name: c.name,
                        cities: []
                    }))
    }

    Process {
        running: Vpn.cli
        command: [Paths.helper("nsh-vpn-servers")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse(text);
                    if (res.ok && res.countries.length > 0)
                        root.countries = res.countries;
                } catch (e) {
                    console.warn("nsh-vpn-servers:", e);
                }
            }
        }
    }

    PopupHeader {
        glyph: String.fromCodePoint(Vpn.connected ? 0xF0582 : 0xF099D)
        glyphColor: Vpn.connected ? Theme.primary : Theme.muted
        title: "Proton VPN"
        status: Vpn.busy ? "Working…" : Vpn.connected ? "Connected  ·  " + Vpn.connection.replace(/^ProtonVPN\s*/, "") : "Disconnected"
        toggle: Vpn.connected ? 1 : 0
        selected: root.hid === "toggle"
        onToggled: Vpn.connected ? Vpn.disconnect() : Vpn.connect(null)

        PopupText {
            visible: Vpn.error !== ""
            width: parent.width
            wrapMode: Text.Wrap
            text: Vpn.error
            color: Theme.urgent
            size: -1
        }
    }

    Row {
        id: quickRow

        width: parent.width
        spacing: Theme.s(8)

        Repeater {
            model: root.quick

            VpnTile {
                required property var modelData
                required property int index

                width: (quickRow.width - quickRow.spacing * (root.nQuick - 1)) / root.nQuick
                glyph: String.fromCodePoint(modelData.glyph)
                selected: root.current === index
                onClicked: {
                    root.current = index;
                    root.activate(index);
                }
            }
        }
    }

    PopupRule {}

    PopupSection {
        text: "SERVERS"
        first: true
    }

    Grid {
        id: pinGrid

        visible: root.nPins > 0
        width: parent.width
        columns: root.pinCols
        spacing: Theme.s(8)

        Repeater {
            model: Vpn.pins

            VpnTile {
                required property var modelData
                required property int index

                width: (pinGrid.width - pinGrid.spacing * (root.pinCols - 1)) / root.pinCols
                glyph: root.pinGlyph(modelData)
                label: modelData.label || modelData.value
                active: root.connectedTo(modelData.kind, modelData.value)
                selected: root.current === root.nQuick + index
                onClicked: {
                    root.current = root.nQuick + index;
                    root.activate(root.current);
                }
            }
        }
    }

    Rectangle {
        visible: root.searching || root.query !== ""
        width: parent.width
        height: Theme.s(34)
        radius: height / 2
        color: Qt.alpha(Theme.bg, 0.45)
        border.width: 1
        border.color: filterField.activeFocus ? Theme.primary : Qt.alpha(Theme.fg, 0.12)

        VimTextField {
            id: filterField

            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            verticalAlignment: TextInput.AlignVCenter
            nav: root.nav
            color: Theme.fg
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            onTextChanged: root.query = text

            PopupText {
                anchors.verticalCenter: parent.verticalCenter
                visible: filterField.text === ""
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
        height: Math.min(contentHeight, Theme.s(300))
        clip: true
        model: root.rows
        currentIndex: root.section === "list" ? root.current - root.listStart : -1
        boundsBehavior: Flickable.StopAtBounds
        onCurrentIndexChanged: if (currentIndex >= 0)
            positionViewAtIndex(currentIndex, ListView.Contain)

        // ListView resets a delegate's x, so the padding is inside it.
        delegate: Item {
            id: rowItem

            required property var modelData
            required property int index

            width: list.width
            height: Theme.s(32)

            PopupRow {
                x: Theme.popupPadding
                width: parent.width - 2 * Theme.popupPadding
                indent: rowItem.modelData.depth * Theme.s(18)
                glyph: rowItem.modelData.kind === "country" ? root.flag(rowItem.modelData.value) : String.fromCodePoint(rowItem.modelData.kind === "server" ? 0xF048B : 0xF0F1D)
                label: rowItem.modelData.label
                detail: [Vpn.isPinned(root.target(rowItem.modelData)) ? "\u{F0403}" : "", rowItem.modelData.kind === "server" ? (rowItem.modelData.p2p ? "P2P " : "") + (rowItem.modelData.tor ? "Tor " : "") + rowItem.modelData.load + "%" : rowItem.modelData.expandable ? (rowItem.modelData.open ? "▾" : "▸") + " " + rowItem.modelData.count : ""].filter(s => s).join("  ")
                active: root.connectedTo(rowItem.modelData.kind, rowItem.modelData.value)
                selected: root.current === root.listStart + rowItem.index
                onClicked: {
                    root.current = root.listStart + rowItem.index;
                    root.activate(root.current);
                }
            }
        }
    }

    PopupText {
        visible: root.rows.length === 0
        width: parent.width
        text: root.countries.length === 0 ? "Loading servers…" : "No matches"
        color: Theme.muted
    }
}
