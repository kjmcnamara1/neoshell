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
    readonly property var devices: net ? net.devices : []
    readonly property var primary: devices.find(d => d.connected && d.gateway) ?? devices.find(d => d.connected) ?? null
    readonly property var wifiDev: devices.find(d => d.type === "wifi") ?? null
    readonly property var curWifi: primary && primary.type === "wifi" && net ? net.wifi.find(w => w.inUse) ?? null : null
    // Rebuilt only when its content changes, so the list does not flicker.
    property var rows: []
    readonly property var rowsNow: {
        const out = devices.map(d => ({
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
                kind: "radio"
            });
        if (net && net.wifiRadio)
            for (const w of net.wifi)
                out.push({
                    kind: "wifi",
                    w: w
                });
        out.push({
            kind: "speedtest"
        });
        if (curWifi)
            out.push({
                kind: "qr"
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
        } else if (r.kind === "speedtest") {
            speedtest();
        } else if (r.kind === "qr") {
            showQr();
        }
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

    function showQr(): void {
        if (qrPath !== "") {
            qrPath = "";
            return;
        }
        const out = Paths.cacheDir + "/wifi-qr.png";
        run(["qr", curWifi.ssid, out], "", res => {
            if (res.ok)
                root.qrPath = res.path + "?" + Date.now();
        });
    }

    function key(name: string, count: int): bool {
        const r = rows[root.current];
        if (name === "toggle" && wifiDev)
            run(["radio", net && net.wifiRadio ? "off" : "on"], "", null);
        else if (name === "refresh")
            run(["scan"], "", null);
        else if (name === "speedtest")
            speedtest();
        else if (name === "qr" && curWifi)
            showQr();
        else if (name === "dismiss" && r && r.kind === "wifi" && r.w.known)
            run(["forget", r.w.ssid], "", null);
        else if (name === "yank" && primary && primary.ip4)
            Quickshell.clipboardText = primary.ip4.split("/")[0];
        else
            return false;
        return true;
    }

    width: 440
    count: rows.length
    hasInput: pwFor !== ""
    hints: [
        {
            action: "activate",
            label: "connect / toggle"
        },
        {
            action: "toggle",
            label: "Wi-Fi on/off"
        },
        {
            action: "dismiss",
            label: "forget"
        },
        {
            action: "refresh",
            label: "rescan"
        },
        {
            action: "speedtest",
            label: "speed test"
        },
        {
            action: "qr",
            label: "share QR"
        },
        {
            action: "yank",
            label: "copy IP"
        },
        {
            action: "close",
            label: "close"
        }
    ]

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

    // Details of the active connection.
    Card {
        width: root.width
        height: details.implicitHeight + 28

        Column {
            id: details

            x: 12
            y: 10
            width: parent.width - 24
            spacing: 3

            Row {
                spacing: 10

                PopupText {
                    text: String.fromCodePoint(!root.primary ? 0xF0319 : root.primary.type === "ethernet" ? 0xF0200 : root.strengthGlyph(root.curWifi ? root.curWifi.signal : 0))
                    size: 8
                    color: root.primary ? Theme.accent : Theme.muted
                    anchors.verticalCenter: parent.verticalCenter
                }

                Column {
                    PopupText {
                        text: !root.net ? "Loading…" : root.primary ? (root.curWifi ? root.curWifi.ssid : root.primary.connection || root.primary.dev) : "Disconnected"
                        size: 2
                        font.bold: true
                    }

                    PopupText {
                        visible: root.primary !== null
                        text: root.primary ? [root.primary.dev, root.primary.type === "ethernet" ? (root.primary.speed > 0 ? root.primary.speed + " Mb/s" : "") : root.curWifi ? root.curWifi.band + " · ch " + root.curWifi.chan + " · " + root.curWifi.signal + "%" : ""].filter(s => s).join("  ·  ") : ""
                        color: Theme.muted
                        size: -1
                    }
                }
            }

            Grid {
                visible: root.primary !== null
                columns: 2
                columnSpacing: 16
                rowSpacing: 2
                topPadding: 6

                Repeater {
                    model: root.primary ? [["IP", root.primary.ip4 || "—"], ["Gateway", root.primary.gateway || "—"], ["IPv6", root.primary.ip6 || "—"], ["↓ / ↑", root.rates[root.primary.dev] ? root.human(root.rates[root.primary.dev].rx) + "  /  " + root.human(root.rates[root.primary.dev].tx) : "…"], ["Ping", (root.net.ping.gateway !== null ? root.net.ping.gateway.toFixed(1) + " ms router" : "router —") + "  ·  " + (root.net.ping.internet !== null ? Math.round(root.net.ping.internet) + " ms internet" : "internet —")]].reduce((a, kv) => a.concat(kv), []) : []

                    PopupText {
                        required property string modelData
                        required property int index

                        text: modelData
                        color: index % 2 === 0 ? Theme.muted : Theme.fg
                        size: -1
                    }
                }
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

            PopupText {
                visible: rowItem.r.kind === "wifi" && (rowItem.index === 0 || root.rows[rowItem.index - 1].kind !== "wifi" || root.rows[rowItem.index - 1].w.known !== rowItem.r.w.known)
                text: rowItem.r.kind === "wifi" ? (rowItem.r.w.known ? "KNOWN NETWORKS" : "OTHER NETWORKS") : ""
                size: -2
                color: Theme.muted
                topPadding: 6
            }

            PopupText {
                visible: rowItem.r.kind === "device" && rowItem.index === 0
                text: "INTERFACES"
                size: -2
                color: Theme.muted
                topPadding: 4
            }

            PopupRow {
                glyph: String.fromCodePoint(rowItem.r.kind === "device" ? (rowItem.r.d.type === "ethernet" ? 0xF0200 : 0xF05A9) : rowItem.r.kind === "radio" ? (root.net && root.net.wifiRadio ? 0xF05A9 : 0xF05AA) : rowItem.r.kind === "wifi" ? root.strengthGlyph(rowItem.r.w.signal) : rowItem.r.kind === "speedtest" ? 0xF04C5 : 0xF0432)
                label: rowItem.r.kind === "device" ? rowItem.r.d.dev + (rowItem.r.d.connection ? "  ·  " + rowItem.r.d.connection : "") : rowItem.r.kind === "radio" ? "Wi-Fi" : rowItem.r.kind === "wifi" ? rowItem.r.w.ssid : rowItem.r.kind === "speedtest" ? (root.speedRunning ? "Testing speed…" : root.speed ? "↓ " + root.speed.down + "  ↑ " + root.speed.up + " Mb/s  ·  " + root.speed.latency + " ms" : "Run speed test") : root.qrPath !== "" ? "Hide QR code" : "Share Wi-Fi as QR code"
                detail: rowItem.r.kind === "device" ? rowItem.r.d.state : rowItem.r.kind === "radio" ? (root.net && root.net.wifiRadio ? "on" : "off") : rowItem.r.kind === "wifi" ? [rowItem.r.w.inUse ? "connected" : "", rowItem.r.w.band, rowItem.r.w.security ? "\u{F033E}" : ""].filter(s => s).join(" ") : ""
                active: rowItem.r.kind === "device" ? rowItem.r.d.connected : rowItem.r.kind === "wifi" ? rowItem.r.w.inUse : rowItem.r.kind === "radio" && root.net !== null && root.net.wifiRadio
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
        height: 34
        radius: height / 2
        color: Qt.alpha(Theme.bg, 0.45)
        border.width: 1
        border.color: Theme.accent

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
