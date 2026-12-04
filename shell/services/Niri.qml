pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// niri state from `niri msg --json event-stream`. Tracks only what the shell
// uses so far: the focused output.
Singleton {
    id: root

    // niri output name (e.g. "DP-2"); "" until the first event arrives.
    property string focusedOutput: ""
    property var workspaceOutputs: ({}) // workspace id -> output name
    property int failures: 0

    // The ShellScreen of the focused output, else the first screen.
    function focusedScreen(): ShellScreen {
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++)
            if (screens[i].name === focusedOutput)
                return screens[i];
        return screens.length > 0 ? screens[0] : null;
    }

    function handle(line: string): void {
        let ev;
        try {
            ev = JSON.parse(line);
        } catch (e) {
            return;
        }
        failures = 0;
        if (ev.WorkspacesChanged) {
            const map = {};
            for (const ws of ev.WorkspacesChanged.workspaces) {
                map[ws.id] = ws.output;
                if (ws.is_focused && ws.output)
                    focusedOutput = ws.output;
            }
            workspaceOutputs = map;
        } else if (ev.WorkspaceActivated && ev.WorkspaceActivated.focused) {
            const out = workspaceOutputs[ev.WorkspaceActivated.id];
            if (out)
                focusedOutput = out;
        }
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

    Timer {
        id: restart

        onTriggered: stream.running = true
    }
}
