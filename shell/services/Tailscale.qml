pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// `tailscale status --json` every 10 s (2 s while a popup asks). up/down need
// root or `sudo tailscale set --operator=$USER` once; the error says so.
// nsh tailscale up | down | toggle | status
Singleton {
    id: root

    property bool available: false
    property bool running: false
    property string tailnet: ""
    property var self: null
    property var peers: []
    property string error: ""
    property bool fast: false

    function refresh(): void {
        if (!statusProc.running)
            statusProc.running = true;
    }

    function setUp(on: bool): void {
        error = "";
        toggleProc.command = ["tailscale", on ? "up" : "down"];
        toggleProc.running = true;
    }

    function device(p: var): var {
        const ips = p.TailscaleIPs || [];
        return {
            host: p.HostName,
            name: String(p.DNSName || "").replace(/\.$/, ""),
            short: String(p.DNSName || p.HostName).split(".")[0],
            ip4: ips.find(i => i.indexOf(":") < 0) || "",
            ip6: ips.find(i => i.indexOf(":") >= 0) || "",
            os: p.OS || "",
            online: p.Online === true,
            exitNode: p.ExitNode === true
        };
    }

    Timer {
        running: true
        repeat: true
        triggeredOnStart: true
        interval: root.fast ? 2000 : 10000
        onTriggered: root.refresh()
    }

    Process {
        id: statusProc

        command: ["sh", "-c", "command -v tailscale >/dev/null || exit 127; tailscale status --json"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "")
                    return;
                try {
                    const d = JSON.parse(text);
                    root.running = d.BackendState === "Running";
                    root.tailnet = d.CurrentTailnet ? d.CurrentTailnet.Name : "";
                    root.self = d.Self ? root.device(d.Self) : null;
                    root.peers = Object.values(d.Peer || {}).map(p => root.device(p)).sort((a, b) => a.short.localeCompare(b.short));
                } catch (e) {
                    console.warn("tailscale:", e);
                }
            }
        }
        onExited: code => root.available = code !== 127
    }

    Process {
        id: toggleProc

        stderr: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                if (/access denied|permission|operator/i.test(t))
                    root.error = "Not allowed: run `sudo tailscale set --operator=$USER` once";
                else if (t !== "" && !/^Success/i.test(t))
                    root.error = t.split("\n").slice(-1)[0];
            }
        }
        onExited: root.refresh()
    }

    IpcHandler {
        target: "tailscale"

        function up(): void {
            root.setUp(true);
        }
        function down(): void {
            root.setUp(false);
        }
        function toggle(): void {
            root.setUp(!root.running);
        }
        function status(): string {
            return JSON.stringify({
                running: root.running,
                tailnet: root.tailnet,
                self: root.self,
                online: root.peers.filter(p => p.online).map(p => p.short),
                error: root.error
            });
        }
    }
}
