.pragma library

// Mirror of the compositor's manual keyboard-shortcuts passthrough (umbriel
// `shortcuts-inhibit-toggle`, niri `toggle-keyboard-shortcuts-inhibit`).
// Neither compositor reports the state over IPC, so the keybind toggles the
// compositor on press and spawns `nsh shortcuts toggleInhibit` on release.
// Keyed by window id (ints on niri, strings on umbriel), matching the
// compositor's per-surface state: it pauses while another window is focused
// and resumes when the window regains focus.
function toggled(map, id) {
    const next = Object.assign({}, map);
    const k = String(id);
    if (next[k])
        delete next[k];
    else
        next[k] = true;
    return next;
}

// Drop entries for windows that no longer exist.
function pruned(map, windows) {
    const ids = new Set(windows.map(w => String(w.id)));
    const next = {};
    for (const k in map)
        if (ids.has(k))
            next[k] = true;
    return Object.keys(next).length === Object.keys(map).length ? map : next;
}

function inhibited(map, focusedId) {
    return focusedId !== null && focusedId !== undefined && map[String(focusedId)] === true;
}
