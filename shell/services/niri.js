.pragma library

// Pure reduction of `niri msg --json event-stream` events into shell state
// (unit-tested in tests/qml/tst_niri.qml). Never mutates its input.
//
// state = {
//   focusedOutput: "DP-2" | "",
//   workspaces: [{id, idx, name, output, is_active, is_focused, is_urgent, active_window_id}],
//   windows:    [{id, title, app_id, workspace_id, is_focused, is_urgent}],
//   layouts:    {names: ["English (US)"], current: 0},
// }

function empty() {
    return {
        focusedOutput: "",
        workspaces: [],
        windows: [],
        layouts: {
            names: [],
            current: 0
        }
    };
}

function pickWorkspace(ws) {
    return {
        id: ws.id,
        idx: ws.idx,
        name: ws.name ?? null,
        output: ws.output ?? null,
        is_active: !!ws.is_active,
        is_focused: !!ws.is_focused,
        is_urgent: !!ws.is_urgent,
        active_window_id: ws.active_window_id ?? null
    };
}

function pickWindow(w) {
    return {
        id: w.id,
        title: w.title ?? "",
        app_id: w.app_id ?? "",
        workspace_id: w.workspace_id ?? null,
        is_focused: !!w.is_focused,
        is_urgent: !!w.is_urgent
    };
}

function withState(state, patch) {
    return Object.assign({}, state, patch);
}

// Workspaces sorted by output then idx, so per-output lists come out in order.
function sortWorkspaces(list) {
    return list.slice().sort((a, b) => (a.output || "").localeCompare(b.output || "") || a.idx - b.idx);
}

function mapWorkspaces(state, fn) {
    return state.workspaces.map(ws => Object.assign({}, ws, fn(ws)));
}

function mapWindows(state, fn) {
    return state.windows.map(w => Object.assign({}, w, fn(w)));
}

// Returns the next state; unknown events return `state` unchanged.
function reduce(state, ev) {
    if (!ev || typeof ev !== "object")
        return state;

    if (ev.WorkspacesChanged) {
        const workspaces = sortWorkspaces(ev.WorkspacesChanged.workspaces.map(pickWorkspace));
        const focused = workspaces.find(ws => ws.is_focused && ws.output);
        return withState(state, {
            workspaces: workspaces,
            focusedOutput: focused ? focused.output : state.focusedOutput
        });
    }

    if (ev.WorkspaceActivated) {
        const id = ev.WorkspaceActivated.id;
        const isFocus = !!ev.WorkspaceActivated.focused;
        const target = state.workspaces.find(ws => ws.id === id);
        if (!target)
            return state;
        const workspaces = mapWorkspaces(state, ws => {
            const patch = {};
            if (ws.output === target.output)
                patch.is_active = ws.id === id;
            if (isFocus)
                patch.is_focused = ws.id === id;
            return patch;
        });
        return withState(state, {
            workspaces: workspaces,
            focusedOutput: isFocus && target.output ? target.output : state.focusedOutput
        });
    }

    if (ev.WorkspaceActiveWindowChanged) {
        const e = ev.WorkspaceActiveWindowChanged;
        return withState(state, {
            workspaces: mapWorkspaces(state, ws => ws.id === e.workspace_id ? {
                    active_window_id: e.active_window_id ?? null
                } : {})
        });
    }

    if (ev.WorkspaceUrgencyChanged) {
        const e = ev.WorkspaceUrgencyChanged;
        return withState(state, {
            workspaces: mapWorkspaces(state, ws => ws.id === e.id ? {
                    is_urgent: !!e.urgent
                } : {})
        });
    }

    if (ev.WindowsChanged)
        return withState(state, {
            windows: ev.WindowsChanged.windows.map(pickWindow)
        });

    if (ev.WindowOpenedOrChanged) {
        const win = pickWindow(ev.WindowOpenedOrChanged.window);
        let windows = state.windows.filter(w => w.id !== win.id);
        if (win.is_focused)
            windows = windows.map(w => w.is_focused ? Object.assign({}, w, {
                    is_focused: false
                }) : w);
        const at = state.windows.findIndex(w => w.id === win.id);
        if (at < 0)
            windows.push(win);
        else
            windows.splice(at, 0, win);
        return withState(state, {
            windows: windows
        });
    }

    if (ev.WindowClosed)
        return withState(state, {
            windows: state.windows.filter(w => w.id !== ev.WindowClosed.id)
        });

    if (ev.WindowFocusChanged) {
        const id = ev.WindowFocusChanged.id ?? null;
        return withState(state, {
            windows: mapWindows(state, w => ({
                        is_focused: w.id === id
                    }))
        });
    }

    if (ev.WindowUrgencyChanged) {
        const e = ev.WindowUrgencyChanged;
        return withState(state, {
            windows: mapWindows(state, w => w.id === e.id ? {
                    is_urgent: !!e.urgent
                } : {})
        });
    }

    if (ev.KeyboardLayoutsChanged) {
        const k = ev.KeyboardLayoutsChanged.keyboard_layouts || {};
        return withState(state, {
            layouts: {
                names: (k.names || []).map(String),
                current: k.current_idx ?? 0
            }
        });
    }

    if (ev.KeyboardLayoutSwitched)
        return withState(state, {
            layouts: {
                names: state.layouts.names,
                current: ev.KeyboardLayoutSwitched.idx ?? 0
            }
        });

    return state;
}

// Name of the active keyboard layout, "" before niri reports one.
function currentLayout(state) {
    const l = state.layouts;
    return l && l.names[l.current] !== undefined ? l.names[l.current] : "";
}

function focusedWindow(state) {
    return state.windows.find(w => w.is_focused) ?? null;
}

// This output's workspaces in idx order, each with `occupied` (has a window)
// and `urgent` (workspace or any of its windows is urgent).
function outputWorkspaces(state, output) {
    return state.workspaces.filter(ws => ws.output === output).map(ws => {
        const wins = state.windows.filter(w => w.workspace_id === ws.id);
        return Object.assign({}, ws, {
            occupied: wins.length > 0,
            urgent: ws.is_urgent || wins.some(w => w.is_urgent)
        });
    });
}

// Id of the workspace `dir` (+1 down, -1 up) from `output`'s active one, or
// -1 at either end (no wrap, like niri's focus-workspace-up/down).
function neighbourWorkspace(state, output, dir) {
    const list = state.workspaces.filter(ws => ws.output === output);
    const i = list.findIndex(ws => ws.is_active);
    const next = i < 0 ? null : list[i + dir];
    return next ? next.id : -1;
}
