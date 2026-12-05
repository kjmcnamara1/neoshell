pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Proton VPN through the official `protonvpn` CLI (proton-vpn-cli; it cannot
// run alongside the GUI app).
// Connected state comes from NetworkManager (any active connection whose name
// starts with "ProtonVPN", or a wireguard/vpn one named in [vpn] match), so it
// is right for the GUI app too. Pins live in ShellState `vpnPins`:
// [{kind: "country"|"city"|"server", value}].
// nsh vpn connect <"" | country | server> | disconnect | toggle | status
Singleton {
    id: root

    property bool cli: false
    property bool connected: false
    property string connection: "" // NM connection name, e.g. "ProtonVPN CH#242"
    property bool busy: false
    property string error: ""
    readonly property var pins: ShellState.get("vpnPins", [])
    readonly property string match: Config.get("vpn.match", "^ProtonVPN")

    function argsFor(target: var): var {
        if (!target || target.kind === "fastest")
            return [];
        if (target.kind === "feature")
            return [target.value];
        return target.kind === "server" ? [target.value] : ["--" + target.kind, target.value];
    }

    function connect(target: var): void {
        run(["protonvpn", "connect"].concat(argsFor(target)));
    }

    function disconnect(): void {
        run(["protonvpn", "disconnect"]);
    }

    function isPinned(t: var): bool {
        return pins.some(p => p.kind === t.kind && p.value === t.value);
    }

    function togglePin(t: var): void {
        if (!t || t.kind === "fastest" || t.kind === "state")
            return;
        ShellState.set("vpnPins", isPinned(t) ? pins.filter(p => !(p.kind === t.kind && p.value === t.value)) : pins.concat([
            {
                kind: t.kind,
                value: t.value,
                label: t.label || t.value
            }
        ]));
    }

    function run(argv: var): void {
        if (!cli) {
            error = "protonvpn CLI not found (install AUR proton-vpn-cli, then `protonvpn signin`)";
            return;
        }
        if (action.running)
            return;
        error = "";
        busy = true;
        action.command = argv;
        action.running = true;
    }

    Timer {
        running: true
        repeat: true
        triggeredOnStart: true
        interval: root.busy ? 1500 : 5000
        onTriggered: if (!nm.running)
            nm.running = true
    }

    Process {
        id: nm

        command: ["sh", "-c", "command -v protonvpn >/dev/null && echo CLI; nmcli -t -f NAME,TYPE connection show --active"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                root.cli = lines[0] === "CLI";
                const re = new RegExp(root.match);
                const hit = lines.find(l => re.test(l.split(":")[0]));
                root.connection = hit ? hit.split(":")[0].replace(/\\:/g, ":") : "";
                root.connected = root.connection !== "";
            }
        }
    }

    Process {
        id: action

        stdout: StdioCollector {
            id: out
        }
        stderr: StdioCollector {
            id: err
        }
        onExited: code => {
            root.busy = false;
            if (code !== 0)
                root.error = (err.text.trim() || out.text.trim() || "protonvpn exited " + code).split("\n").slice(-1)[0];
            nm.running = true;
        }
    }

    IpcHandler {
        target: "vpn"

        function connect(target: string): void {
            root.connect(target === "" ? null : /#/.test(target) ? {
                kind: "server",
                value: target
            } : {
                kind: "country",
                value: target
            });
        }
        function disconnect(): void {
            root.disconnect();
        }
        function toggle(): void {
            root.connected ? root.disconnect() : root.connect(null);
        }
        function status(): string {
            return JSON.stringify({
                cli: root.cli,
                connected: root.connected,
                connection: root.connection,
                busy: root.busy,
                error: root.error,
                pins: root.pins
            });
        }
    }
}
