pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.components
import qs.config
import qs.theme

// NetworkManager panel (helpers/nsh-net, polled every 3 s while open): the
// active connection's details (IP, gateway, live rx/tx, ping to router and
// internet, Wi-Fi band or link speed), interfaces (Enter connects/disconnects
// one), the Wi-Fi radio (T), networks (Enter joins, asking for a password
// inline when needed, or disconnects; x/dd forgets a saved one), a speed test
// (s) and a QR code to share the current Wi-Fi (Q). r rescans.
BarPopup {
    id: root

    property var net: null
    property var prev: ({})
    property var rates: ({})
    property string message: ""
    property bool messageError: false
    property string pwFor: "" // SSID whose password field is open
    property var speed: null
    property bool speedRunning: false
    property string qrPath: ""
    property string qrFor: "" // SSID the shown QR code joins
    readonly property var devices: net ? net.devices : []
    readonly property var primary: devices.find(d => d.connected && d.gateway) ?? devices.find(d => d.connected) ?? null
    readonly property var wifiDev: devices.find(d => d.type === "wifi") ?? null
    readonly property var curWifi: primary && primary.type === "wifi" && net ? net.wifi.find(w => w.inUse) ?? null : null
    // Rebuilt only when its content changes, so the list does not flicker.
    property var rows: []
    readonly property var rowsNow: {
        // Wi-Fi devices are the single "Wi-Fi" (radio) row, not interfaces too.
        const out = devices.filter(d => d.type !== "wifi").map(d => ({
                    kind: "device",
                    d: {
                        dev: d.dev,
                        type: d.type,
                        state: d.state,
                        connection: d.connection,
                        connected: d.connected
                    }
                }));
        if (wifiDev)
            out.push({
                kind: "radio",
                dev: wifiDev.dev,
                state: wifiDev.state
            });
        if (net && net.wifiRadio)
            for (const w of net.wifi)
                out.push({
                    kind: "wifi",
                    w: w
                });
        return out;
    }
    onRowsNowChanged: {
        if (JSON.stringify(rowsNow) !== JSON.stringify(rows))
            rows = rowsNow;
    }

    function human(bps: real): string {
        return bps >= 1e6 ? (bps / 1e6).toFixed(1) + " MB/s" : bps >= 1e3 ? Math.round(bps / 1e3) + " kB/s" : Math.round(bps) + " B/s";
    }

    function strengthGlyph(s: int): int {
        return s > 75 ? 0xF0928 : s > 50 ? 0xF0925 : s > 25 ? 0xF0922 : 0xF091F;
    }

    function say(text: string, error: bool): void {
        message = text;
        messageError = error;
    }

    function run(args: var, stdinText: string, done: var): void {
        runner.createObject(root, {
            args: args,
            stdinText: stdinText,
            done: done,
            running: true
        });
    }

    function activate(i: int): void {
        if (pwFor !== "") {
            const ssid = pwFor;
            pwFor = "";
            nav.mode = "normal";
            say("Connecting to " + ssid + "…", false);
            run(["connect", ssid, "--password-stdin"], pwField.text + "\n", null);
            return;
        }
        const r = rows[i];
        if (!r)
            return;
        if (r.kind === "device") {
            say((r.d.connected ? "Disconnecting " : "Connecting ") + r.d.dev + "…", false);
            run(["device", r.d.dev, r.d.connected ? "down" : "up"], "", null);
        } else if (r.kind === "radio") {
            run(["radio", net.wifiRadio ? "off" : "on"], "", null);
        } else if (r.kind === "wifi") {
            if (r.w.inUse) {
                run(["device", wifiDev.dev, "down"], "", null);
            } else if (r.w.known || r.w.security === "") {
                say("Connecting to " + r.w.ssid + "…", false);
                run(["connect", r.w.ssid], "", res => {
                    if (!res.ok && /secret|password|key/i.test(res.error))
                        askPassword(r.w.ssid);
                });
            } else {
                askPassword(r.w.ssid);
            }
        }
    }

    // Every NetworkManager interface on or off (the header switch).
    function toggleAll(): void {
        if (net)
            run(["networking", net.networking ? "off" : "on"], "", null);
    }

    function askPassword(ssid: string): void {
        pwFor = ssid;
        pwField.text = "";
        say("Password for " + ssid + " (Enter joins, Esc cancels)", false);
        nav.mode = "insert";
        pwField.forceActiveFocus();
    }

    function speedtest(): void {
        if (speedRunning)
            return;
        speedRunning = true;
        speed = null;
        run(["speedtest"], "", res => {
            root.speedRunning = false;
            if (res.ok)
                root.speed = res;
        });
    }

    // SSID to share: the selected row if it is a saved network, else the
    // one in use, else any saved network in range; "" if none.
    function qrTarget(r: var): string {
        if (r && r.kind === "wifi" && (r.w.known || r.w.inUse))
            return r.w.ssid;
        const nets = net ? net.wifi : [];
        const w = nets.find(w => w.inUse) ?? nets.find(w => w.known);
        return w ? w.ssid : "";
    }

    function showQr(r: var): void {
        const ssid = qrTarget(r);
        if (qrPath !== "" && (ssid === qrFor || !r || r.kind !== "wifi")) {
            qrPath = "";
            qrFor = "";
            return;
        }
        if (ssid === "") {
            say("No saved Wi-Fi network to share", true);
            return;
        }
        const out = Paths.cacheDir + "/wifi-qr.png";
        run(["qr", ssid, out], "", res => {
            if (res.ok) {
                root.qrFor = ssid;
                root.qrPath = res.path + "?" + Date.now();
            }
        });
    }

    function key(name: string, count: int): bool {
        const r = rows[root.current];
        if (name === "toggle")
            toggleAll();
        else if (name === "refresh")
            run(["scan"], "", null);
        else if (name === "speedtest")
            speedtest();
        else if (name === "qr")
            showQr(r);
        else if (name === "dismiss" && r && r.kind === "wifi" && r.w.known)
            run(["forget", r.w.ssid], "", null);
        else if (name === "yank" && primary && primary.ip4)
            Quickshell.clipboardText = primary.ip4.split("/")[0];
        else
            return false;
        return true;
    }

    width: Theme.s(400)
    headerIds: (qrTarget(null) !== "" || qrPath !== "" ? ["qr"] : []).concat(["speed"], net ? ["toggle"] : [])
    headerLabels: ({
            qr: "share QR",
            speed: "speed test",
            toggle: "networking on/off"
        })
    function headerActivate(id: string): void {
        if (id === "qr")
            showQr(null);
        else if (id === "speed")
            speedtest();
        else
            toggleAll();
    }
    count: rows.length
    hasInput: pwFor !== ""
    hints: {
        const r = rows[current];
        const out = [];
        if (pwFor !== "")
            return [
                {
                    action: "activate",
                    label: "join"
                },
                {
                    action: "close",
                    label: "cancel"
                }
            ];
        if (r)
            out.push({
                action: "activate",
                label: r.kind === "radio" ? "Wi-Fi on/off" : r.kind === "device" ? (r.d.connected ? "disconnect" : "connect") : r.w.inUse ? "disconnect" : "join"
            });
        out.push({
            action: "toggle",
            label: "networking on/off"
        });
        if (r && r.kind === "wifi" && r.w.known)
            out.push({
                action: "dismiss",
                label: "forget"
            });
        if (net && net.wifiRadio)
            out.push({
                action: "refresh",
                label: "rescan"
            });
        out.push({
            action: "speedtest",
            label: "speed test"
        });
        if (qrTarget(r) !== "")
            out.push({
                action: "qr",
                label: "share QR"
            });
        if (primary && primary.ip4)
            out.push({
                action: "yank",
                label: "copy IP"
            });
        out.push({
            action: "close",
            label: "close"
        });
        return out;
    }

    Connections {
        target: root.nav

        function onModeChanged(): void {
            if (root.nav.mode === "normal" && root.pwFor !== "") {
                root.pwFor = "";
                root.say("", false);
            }
        }
    }

    Component {
        id: runner

        Process {
            id: proc

            property var args: []
            property string stdinText: ""
            property var done: null

            command: [Paths.helper("nsh-net")].concat(args)
            stdinEnabled: stdinText !== ""
            onStarted: {
                if (proc.stdinText !== "") {
                    proc.write(proc.stdinText);
                    proc.stdinEnabled = false;
                }
            }
            stdout: StdioCollector {
                onStreamFinished: {
                    let res = {
                        ok: false,
                        error: "no output"
                    };
                    try {
                        res = JSON.parse(text);
                    } catch (e) {}
                    if (!res.ok)
                        root.say(res.error, true);
                    else if (["status", "scan", "speedtest", "qr"].indexOf(proc.args[0]) < 0)
                        root.say("", false);
                    if (proc.done)
                        proc.done(res);
                    if (proc.args[0] !== "status") {
                        poll.restart();
                        poll.triggered();
                    }
                    proc.destroy();
                }
            }
        }
    }

    Timer {
        id: poll

        running: true
        repeat: true
        triggeredOnStart: true
        interval: 3000
        onTriggered: root.run(["status"], "", res => {
            if (!res.ok)
                return;
            const r = {};
            for (const d of res.devices) {
                const p = root.prev[d.dev];
                if (p && res.time > p.time)
                    r[d.dev] = {
                        rx: (d.rx - p.rx) / (res.time - p.time),
                        tx: (d.tx - p.tx) / (res.time - p.time)
                    };
            }
            const prev = {};
            for (const d of res.devices)
                prev[d.dev] = {
                    rx: d.rx,
                    tx: d.tx,
                    time: res.time
                };
            root.prev = prev;
            root.rates = r;
            root.net = res;
        })
    }

    Component.onCompleted: run(["scan"], "", null)

    PopupHeader {
        glyph: String.fromCodePoint(!root.net || !root.net.networking || !root.primary ? 0xF0319 : root.primary.type === "ethernet" ? 0xF0317 : root.strengthGlyph(root.curWifi ? root.curWifi.signal : 0))
        glyphColor: root.primary ? Theme.primary : Theme.muted
        title: !root.net ? "Loading…" : root.primary ? (root.curWifi ? root.curWifi.ssid : root.primary.connection || root.primary.dev) : "Disconnected"
        status: root.primary ? [root.primary.dev, root.primary.type === "ethernet" ? (root.primary.speed > 0 ? root.primary.speed + " Mb/s" : "") : root.curWifi ? root.curWifi.band + " · ch " + root.curWifi.chan + " · " + root.curWifi.signal + "%" : ""].filter(s => s).join("  ·  ") : root.net && !root.net.networking ? "Networking off" : ""
        toggle: root.net ? (root.net.networking ? 1 : 0) : -1
        selected: root.hid === "toggle"
        onToggled: root.toggleAll()

        actions: [
            HeaderButton {
                visible: root.qrTarget(null) !== "" || root.qrPath !== ""
                width: visible ? Theme.s(30) : 0
                glyph: String.fromCodePoint(0xF0432) // qrcode
                active: root.qrPath !== ""
                selected: root.hid === "qr"
                onClicked: root.showQr(null)
            },
            HeaderButton {
                glyph: String.fromCodePoint(0xF04C5) // speedometer
                active: root.speed !== null
                busy: root.speedRunning
                selected: root.hid === "speed"
                onClicked: root.speedtest()
            }
        ]

        PopupText {
            width: parent.width
            visible: root.speedRunning || root.speed !== null
            text: root.speedRunning ? "Testing speed with fast.com (about 25 s)…" : root.speed ? "↓ " + root.speed.down + "  ↑ " + root.speed.up + " Mb/s  ·  " + root.speed.latency + " ms" + (root.speed.server ? "  ·  " + root.speed.server : "") : ""
            color: Theme.muted
            size: -1
        }

        Grid {
            visible: root.primary !== null
            width: parent.width
            columns: 2
            rowSpacing: 4

            LabelValue {
                width: parent.width / 2
                label: "Ping"

                PopupText {
                    text: String.fromCodePoint(0xF0469) + " " + (root.net && root.net.ping.gateway !== null ? root.net.ping.gateway.toFixed(1) + " ms" : "—")
                }

                PopupText {
                    text: String.fromCodePoint(0xF059F) + " " + (root.net && root.net.ping.internet !== null ? Math.round(root.net.ping.internet) + " ms" : "—")
                }
            }

            PopupText {
                width: parent.width / 2
                horizontalAlignment: Text.AlignRight
                text: root.primary && root.rates[root.primary.dev] ? "↓ " + root.human(root.rates[root.primary.dev].rx) + "   ↑ " + root.human(root.rates[root.primary.dev].tx) : "↓ …   ↑ …"
            }

            LabelValue {
                width: parent.width / 2
                label: "IP"
                value: root.primary ? root.primary.ip4 || "—" : ""
            }

            LabelValue {
                width: parent.width / 2
                alignRight: true
                label: "Gateway"
                value: root.primary ? root.primary.gateway || "—" : ""
            }
        }
    }

    Repeater {
        model: root.rows

        Column {
            id: rowItem

            required property var modelData
            required property int index
            readonly property var r: modelData

            width: root.width

            PopupSection {
                visible: rowItem.r.kind === "wifi" && (rowItem.index === 0 || root.rows[rowItem.index - 1].kind !== "wifi" || root.rows[rowItem.index - 1].w.known !== rowItem.r.w.known)
                first: rowItem.index === 0
                text: rowItem.r.kind === "wifi" ? (rowItem.r.w.known ? "KNOWN NETWORKS" : "OTHER NETWORKS") : ""
            }

            PopupSection {
                visible: (rowItem.r.kind === "device" || rowItem.r.kind === "radio") && rowItem.index === 0
                first: true
                text: "INTERFACES"
            }

            PopupRow {
                glyph: String.fromCodePoint(rowItem.r.kind === "device" ? (rowItem.r.d.type === "ethernet" ? 0xF0317 : 0xF05A9) : rowItem.r.kind === "radio" ? (root.net && root.net.wifiRadio ? 0xF05A9 : 0xF05AA) : rowItem.r.kind === "wifi" ? root.strengthGlyph(rowItem.r.w.signal) : 0xF0432)
                label: rowItem.r.kind === "device" ? rowItem.r.d.dev + (rowItem.r.d.connection ? "  ·  " + rowItem.r.d.connection : "") : rowItem.r.kind === "radio" ? "Wi-Fi  ·  " + rowItem.r.dev : rowItem.r.kind === "wifi" ? rowItem.r.w.ssid : ""
                detail: rowItem.r.kind === "device" ? (rowItem.r.d.connected ? "" : rowItem.r.d.state) : rowItem.r.kind === "radio" ? (root.net && root.net.wifiRadio && rowItem.r.state !== "connected" ? rowItem.r.state : "") : rowItem.r.kind === "wifi" ? [rowItem.r.w.inUse ? "connected" : "", rowItem.r.w.band, rowItem.r.w.security ? "\u{F033E}" : ""].filter(s => s).join(" ") : ""
                active: rowItem.r.kind === "wifi" && rowItem.r.w.inUse
                toggle: rowItem.r.kind === "device" ? (rowItem.r.d.connected ? 1 : 0) : rowItem.r.kind === "radio" ? (root.net && root.net.wifiRadio ? 1 : 0) : -1
                selected: root.current === rowItem.index
                onClicked: {
                    root.current = rowItem.index;
                    root.activate(rowItem.index);
                }
            }
        }
    }

    // Password for the network being joined (pwFor).
    Rectangle {
        visible: root.pwFor !== ""
        width: root.width
        height: Theme.s(34)
        radius: height / 2
        color: Qt.alpha(Theme.bg, 0.45)
        border.width: 1
        border.color: Theme.primary

        VimTextField {
            id: pwField

            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            verticalAlignment: TextInput.AlignVCenter
            nav: root.nav
            echoMode: TextInput.Password
            color: Theme.fg
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            font.letterSpacing: 4
        }
    }

    Image {
        visible: root.qrPath !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        source: root.qrPath !== "" ? "file://" + root.qrPath : ""
        width: 220
        height: 220
        fillMode: Image.PreserveAspectFit
        smooth: false
        cache: false
    }

    PopupText {
        visible: root.message !== ""
        width: root.width
        wrapMode: Text.Wrap
        text: root.message
        color: root.messageError ? Theme.urgent : Theme.muted
        size: -1
    }
}
