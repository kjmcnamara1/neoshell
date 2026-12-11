.pragma library

.import "niri.js" as N

// Pure reduction of `umbriel subscribe windows,workspaces,keyboard_layout,overview`
// lines into niri.js's state shape, so every Compositor consumer works on
// both compositors (unit-tested in tests/qml/tst_umbriel.qml). Each line is
// {"event": family, "data": full snapshot of that family}. Ids are strings
// ("ws-2", hex window ids). Windows also carry `pid`, `output` and `rect`
// (global logical points), which niri can't give.

function pickWorkspace(ws) {
    return {
        id: ws.id,
        idx: ws.index,
        name: ws.named ? ws.name : null,
        output: ws.output ?? null,
        is_active: !!ws.active,
        is_focused: !!ws.focused,
        is_urgent: !!ws.urgent,
        active_window_id: ws.focused_window || null
    };
}

// `active` is the seat's focus; umbriel's `focused` means focused within its workspace.
function pickWindow(w) {
    return {
        id: w.id,
        title: w.title ?? "",
        app_id: w.app_id ?? "",
        workspace_id: w.workspace || null,
        is_focused: !!w.active,
        is_urgent: !!w.urgent,
        is_floating: !!w.floating,
        pos: w.floating ? null : [w.column + 1, w.row + 1],
        pid: w.pid ?? -1,
        output: w.output ?? "",
        visible: !!w.visible,
        // niri's names, for windowinfo.js rows
        layout: {
            pos_in_scrolling_layout: w.floating ? null : [w.column + 1, w.row + 1],
            window_size: [w.w, w.h]
        },
        rect: {
            x: w.x,
            y: w.y,
            width: w.w,
            height: w.h
        }
    };
}

// Returns the next state; unknown events return `state` unchanged.
function reduce(state, ev) {
    const d = ev ? ev.data : null;
    if (ev.event === "workspaces" && Array.isArray(d)) {
        const workspaces = N.sortWorkspaces(d.map(pickWorkspace));
        const f = workspaces.find(ws => ws.is_focused);
        return N.withState(state, {
            workspaces: workspaces,
            focusedOutput: f ? f.output : state.focusedOutput
        });
    }
    if (ev.event === "windows" && Array.isArray(d))
        return N.withState(state, {
            windows: d.map(pickWindow)
        });
    if (ev.event === "keyboard_layout" && d)
        return N.withState(state, {
            layouts: {
                names: d.names || [],
                current: d.current_index ?? 0
            }
        });
    if (ev.event === "overview" && d)
        return N.withState(state, {
            overviewOpen: !!d.open
        });
    return state;
}

// `umbriel msg` argv for the next submap sync step, or null when already in
// the desired state: enter `overview` while the overview is open and enabled,
// leave it otherwise (umbriel has no overview-scoped binds; `submap[overview],…`
// binds in the config then only fire there). Both overviews share the submap.
// `entered` tracks whether the caller pushed the level, so repeats and
// disabling mid-overview stay balanced. Compositor calls this on transitions.
function submapTransition(open, enabled, entered) {
    if (entered && (!open || !enabled))
        return ["submap", "reset"];
    if (!entered && open && enabled)
        return ["submap", "overview"];
    return null;
}
