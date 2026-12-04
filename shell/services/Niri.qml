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

    // `niri msg action <args>` on `output`: index-based actions act on the
    // focused monitor, so focus that output first.
    function actOn(output: string, args: var): void {
        Quickshell.execDetached(["sh", "-c", 'niri msg action focus-monitor "$1" && shift && niri msg action "$@"', "sh", output].concat(args));
    }

    function focusWorkspace(output: string, idx: int): void {
        actOn(output, ["focus-workspace", String(idx)]);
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

    Timer {
        id: restart

        onTriggered: stream.running = true
    }
}
