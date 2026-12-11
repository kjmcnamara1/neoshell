pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import "niri.js" as N
import "umbriel.js" as U
import "shortcuts.js" as S

// Compositor state, from niri (`niri msg --json event-stream`, niri.js) when
// $NIRI_SOCKET is set, else from umbriel (`umbriel subscribe`, umbriel.js,
// which maps into the same shape). Ids are ints on niri, strings on umbriel.
Singleton {
    id: root

    readonly property bool umbriel: (Quickshell.env("NIRI_SOCKET") ?? "") === ""
    property var state: N.empty()
    // Output name (e.g. "DP-2"); "" until the first event arrives.
    readonly property string focusedOutput: state.focusedOutput
    // [{id, idx, name, output, is_active, is_focused, is_urgent, active_window_id}]
    readonly property var workspaces: state.workspaces
    // [{id, title, app_id, workspace_id, is_focused, is_urgent}]
    readonly property var windows: state.windows
    readonly property var focusedWindow: N.focusedWindow(state)
    // Active keyboard layout name ("English (US)"), "" until it is reported.
    readonly property string keyboardLayout: N.currentLayout(state)
    readonly property bool overviewOpen: state.overviewOpen
    readonly property bool overviewSubmapEnabled: Config.get("umbriel.overviewSubmap", false) === true
    // Whether we pushed the `overview` submap level (umbriel only).
    property bool overviewSubmapEntered: false
    // Manual shortcuts passthrough, mirrored per window (services/shortcuts.js):
    // the compositor toggles on the escape-hatch press, the bind's release
    // spawns `nsh shortcuts toggleInhibit` to flip this. True while the
    // focused window's key binds are being forwarded to it instead.
    property var shortcutsMap: ({})
    readonly property bool shortcutsInhibited: S.inhibited(shortcutsMap, focusedWindow ? focusedWindow.id : null)

    // Fires from toggleShortcutsInhibit() only (not on focus changes), so the
    // OSD does not pop up when alt-tabbing between windows.
    signal shortcutsToggled(on: bool)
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

    // One output's active workspace windows as an app strip (niri.js outputApps).
    function outputApps(output: string): var {
        return N.outputApps(state, output);
    }

    // Focus a workspace by id. Never `focus-monitor` first: niri warps the
    // cursor to the monitor centre on that action. A bar click has already
    // made its output active, so niri switches in place without a warp.
    function focusWorkspace(id: var): void {
        if (umbriel) {
            const ws = workspaces.find(w => w.id === id);
            if (ws)
                msg(["workspace-switch", "--index", String(ws.idx), "--output", ws.output]);
            return;
        }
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
        const ws = N.neighbourWorkspace(state, output, dir);
        if (ws)
            focusWorkspace(ws.id);
    }

    // Focus the column left (dir -1) or right (+1) of the focused one.
    function focusColumn(dir: int): void {
        if (umbriel)
            msg([dir < 0 ? "window-focus-left" : "window-focus-right"]);
        else
            action(dir < 0 ? {
                FocusColumnLeft: {}
            } : {
                FocusColumnRight: {}
            });
    }

    function toggleOverview(): void {
        if (umbriel)
            msg(["overview-toggle"]);
        else
            Quickshell.execDetached(["niri", "msg", "action", "toggle-overview"]);
    }

    // The argv that powers every monitor off.
    function monitorsOffArgv(): var {
        return umbriel ? ["umbriel", "msg", "dpms-off"] : ["niri", "msg", "action", "power-off-monitors"];
    }

    // The argv that powers every monitor back on, or null where input already
    // does it (niri). umbriel only re-enables outputs that hotplug, so monitors
    // that stay connected through standby/suspend would stay off.
    function monitorsOnArgv(): var {
        return umbriel ? ["umbriel", "msg", "dpms-on"] : null;
    }

    // `umbriel msg <args>`.
    function msg(args: var): void {
        Quickshell.execDetached(["umbriel", "msg"].concat(args));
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

    function focusWindow(id: var): void {
        if (umbriel)
            msg(["window-focus", String(id)]);
        else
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
        const next = umbriel ? U.reduce(state, ev) : N.reduce(state, ev);
        if (next !== state)
            state = next;
    }

    function toggleShortcutsInhibit(): void {
        if (focusedWindow) {
            shortcutsMap = S.toggled(shortcutsMap, focusedWindow.id);
            shortcutsToggled(shortcutsInhibited);
        }
    }

    onWindowsChanged: shortcutsMap = S.pruned(shortcutsMap, windows)

    // Keep umbriel's `overview` submap entered exactly while the overview is
    // open, whatever opened it (bind, gesture, hot corner, bar click), unless
    // [umbriel] overviewSubmap is false.
    // shortcut: `reset` pops one level, so a submap entered from an overview
    // bind would strand `overview` after close; upgrade to querying
    // `umbriel submap` if nested submaps from overview binds become a thing.
    function syncOverviewSubmap(): void {
        if (!umbriel)
            return;
        const argv = U.submapTransition(overviewOpen, overviewSubmapEnabled, overviewSubmapEntered);
        if (argv) {
            msg(argv);
            overviewSubmapEntered = argv[1] === "overview";
        }
    }

    onOverviewOpenChanged: syncOverviewSubmap()
    onOverviewSubmapEnabledChanged: syncOverviewSubmap()

    IpcHandler {
        target: "shortcuts"

        function toggleInhibit(): void {
            root.toggleShortcutsInhibit();
        }
        function status(): string {
            return root.shortcutsInhibited ? "inhibited" : "not inhibited";
        }
    }

    Process {
        id: stream

        running: true
        command: root.umbriel ? ["umbriel", "subscribe", "windows,workspaces,keyboard_layout,overview"] : ["niri", "msg", "--json", "event-stream"]
        stdout: SplitParser {
            onRead: line => root.handle(line)
        }
        onExited: (code, status) => {
            restart.interval = Math.min(30000, 500 * Math.pow(2, root.failures));
            root.failures++;
            console.warn("compositor event stream exited (" + code + "), restarting in", restart.interval, "ms");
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
