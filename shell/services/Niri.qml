pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "niri.js" as N

// niri state from `niri msg --json event-stream`, reduced by niri.js.
Singleton {
    id: root

    property var state: N.empty()
    // niri output name (e.g. "DP-2"); "" until the first event arrives.
    readonly property string focusedOutput: state.focusedOutput
    // [{id, idx, name, output, is_active, is_focused, is_urgent, active_window_id}]
    readonly property var workspaces: state.workspaces
    // [{id, title, app_id, workspace_id, is_focused, is_urgent}]
    readonly property var windows: state.windows
    readonly property var focusedWindow: N.focusedWindow(state)
    // Active keyboard layout name ("English (US)"), "" until niri reports it.
    readonly property string keyboardLayout: N.currentLayout(state)
    property int failures: 0
    // JSON lines waiting for the action socket to connect.
    property var queue: []

    // The ShellScreen of the focused output, else the first screen.
    function focusedScreen(): ShellScreen {
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++)
            if (screens[i].name === focusedOutput)
                return screens[i];
        return screens.length > 0 ? screens[0] : null;
    }

    // Workspaces of one output in idx order, plus `occupied` and `urgent`.
    function outputWorkspaces(output: string): var {
        return N.outputWorkspaces(state, output);
    }

    // One output's windows as an app strip (niri.js outputApps).
    function outputApps(output: string): var {
        return N.outputApps(state, output);
    }

    // Focus a workspace by id. Never `focus-monitor` first: niri warps the
    // cursor to the monitor centre on that action. A bar click has already
    // made its output active, so niri switches in place without a warp.
    function focusWorkspace(id: int): void {
        action({
            FocusWorkspace: {
                reference: {
                    Id: id
                }
            }
        });
    }

    // Workspace above (dir -1) or below (+1) `output`'s active one; no wrap.
    function stepWorkspace(output: string, dir: int): void {
        const id = N.neighbourWorkspace(state, output, dir);
        if (id >= 0)
            focusWorkspace(id);
    }

    // A niri IPC Action as JSON on $NIRI_SOCKET (`niri msg` can't name a
    // workspace by id). Queued until the socket (re)connects.
    function action(act: var): void {
        queue.push(JSON.stringify({
            Action: act
        }));
        if (ipc.connected)
            drain();
        else
            ipc.connected = true;
    }

    function drain(): void {
        while (queue.length > 0)
            ipc.write(queue.shift() + "\n");
        ipc.flush();
    }

    function focusWindow(id: int): void {
        Quickshell.execDetached(["niri", "msg", "action", "focus-window", "--id", String(id)]);
    }

    function handle(line: string): void {
        let ev;
        try {
            ev = JSON.parse(line);
        } catch (e) {
            return;
        }
        failures = 0;
        const next = N.reduce(state, ev);
        if (next !== state)
            state = next;
    }

    Process {
        id: stream

        running: true
        command: ["niri", "msg", "--json", "event-stream"]
        stdout: SplitParser {
            onRead: line => root.handle(line)
        }
        onExited: (code, status) => {
            restart.interval = Math.min(30000, 500 * Math.pow(2, root.failures));
            root.failures++;
            console.warn("niri event-stream exited (" + code + "), restarting in", restart.interval, "ms");
            restart.start();
        }
    }

    Socket {
        id: ipc

        path: Quickshell.env("NIRI_SOCKET") ?? ""
        onConnectedChanged: if (connected)
            root.drain()
        onError: err => {
            console.warn("niri socket error", err, "- dropping", root.queue.length, "action(s)");
            root.queue = [];
        }
        parser: SplitParser {
            onRead: line => {
                if (!line.startsWith('{"Ok"'))
                    console.warn("niri action failed:", line);
            }
        }
    }

    Timer {
        id: restart

        onTriggered: stream.running = true
    }
}
