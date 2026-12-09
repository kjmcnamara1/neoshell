.pragma library

// Pure helpers for the window info popup (`nsh windowinfo`). Input is niri's
// window JSON (`niri msg -j focused-window` / `pick-window`), the Compositor service's
// workspaces and /proc info from parseProc.

// Output of: readlink exe; cmdline (NUL→space); readlink cwd — one per line.
function parseProc(text) {
    const l = String(text || "").split("\n");
    return {
        exe: (l[0] || "").trim(),
        cmd: (l[1] || "").trim(),
        cwd: (l[2] || "").trim()
    };
}

function yesNo(b) {
    return b ? "yes" : "no";
}

function pair(p, sep) {
    return Math.round(p[0]) + sep + Math.round(p[1]);
}

function isPair(p) {
    return Array.isArray(p) && p.length === 2;
}

// [{label, value}] for every field niri reports; absent fields are omitted.
function rows(win, workspaces, proc) {
    if (!win)
        return [];
    const out = [];
    const add = (label, value) => {
        if (value !== undefined && value !== null && value !== "")
            out.push({
                label: label,
                value: String(value)
            });
    };
    add("Title", win.title);
    add("App ID", win.app_id);
    add("Window ID", win.id);
    add("PID", win.pid);
    const ws = (workspaces || []).find(w => w.id === win.workspace_id);
    if (ws) {
        add("Workspace", ws.idx + (ws.name ? " · " + ws.name : "") + " (id " + ws.id + ")");
        add("Output", ws.output);
    } else if (win.workspace_id !== undefined && win.workspace_id !== null) {
        add("Workspace", "id " + win.workspace_id);
    }
    if (win.is_floating !== undefined)
        add("Floating", yesNo(win.is_floating));
    if (win.is_focused !== undefined)
        add("Focused", yesNo(win.is_focused));
    if (win.is_urgent !== undefined)
        add("Urgent", yesNo(win.is_urgent));
    const lay = win.layout || {};
    const pos = lay.pos_in_scrolling_layout;
    if (isPair(pos))
        add("Position", "column " + pos[0] + ", tile " + pos[1]);
    else if (win.is_floating)
        add("Position", "floating");
    if (isPair(lay.tile_size))
        add("Tile size", pair(lay.tile_size, " × "));
    if (isPair(lay.window_size))
        add("Window size", pair(lay.window_size, " × "));
    if (isPair(lay.window_offset_in_tile))
        add("Offset in tile", pair(lay.window_offset_in_tile, ", "));
    if (isPair(lay.tile_pos_in_workspace_view))
        add("Tile position", pair(lay.tile_pos_in_workspace_view, ", "));
    if (proc) {
        add("Executable", proc.exe);
        add("Command", proc.cmd);
        add("Working dir", proc.cwd);
    }
    return out;
}

// "label: value" lines, values aligned.
function asText(rs) {
    const w = rs.reduce((m, r) => Math.max(m, r.label.length), 0);
    return rs.map(r => (r.label + ":").padEnd(w + 1) + " " + r.value).join("\n");
}
