.pragma library

// Region selection for the screenshot overlay (pure; tests/qml/tst_screenshot.qml).
// All coordinates are global logical points (niri's layout space, what grim -g
// takes). A state is {phase, cursor:{x,y}, anchor:{x,y}|null, dragging}:
//   idle      — only a cursor; the mouse hovers it, hjkl nudges it.
//   anchoring — `v`/Space or a mouse press fixed `anchor`; the cursor is the
//               active corner (hover/drag/hjkl resize), `o` swaps the corners.
//   selecting — the rect is settled (mouse release, `Tab`): hover no longer moves
//               it, hjkl still resizes the active corner. `Enter` captures.
// `Enter` works in anchoring too; a press always starts a fresh drag.

function create(x, y) {
    return {
        phase: "idle",
        cursor: {
            x: x,
            y: y
        },
        anchor: null,
        dragging: false
    };
}

function clampPoint(p, b) {
    if (!b)
        return p;
    return {
        x: Math.min(Math.max(p.x, b.x), b.x + b.width),
        y: Math.min(Math.max(p.y, b.y), b.y + b.height)
    };
}

function withCursor(s, p, bounds) {
    return Object.assign({}, s, {
        cursor: clampPoint(p, bounds)
    });
}

// Keyboard nudge: moves the cursor in every phase.
function nudge(s, dx, dy, bounds) {
    return withCursor(s, {
        x: s.cursor.x + dx,
        y: s.cursor.y + dy
    }, bounds);
}

// Pointer motion: follows the mouse unless the selection is settled.
function hover(s, x, y, bounds) {
    if (s.phase === "selecting" && !s.dragging)
        return s;
    return withCursor(s, {
        x: x,
        y: y
    }, bounds);
}

// `v`/Space: fix the anchor at the cursor (again: re-anchor there).
function anchor(s) {
    return Object.assign({}, s, {
        phase: "anchoring",
        anchor: {
            x: s.cursor.x,
            y: s.cursor.y
        },
        dragging: false
    });
}

function press(s, x, y, bounds) {
    const a = anchor(withCursor(s, {
        x: x,
        y: y
    }, bounds));
    a.dragging = true;
    return a;
}

// Mouse release: a real rect settles; a click without a drag goes back to idle.
function release(s, x, y, bounds) {
    const t = Object.assign({}, withCursor(s, {
        x: x,
        y: y
    }, bounds), {
        dragging: false
    });
    if (!rect(t))
        return Object.assign(t, {
            phase: "idle",
            anchor: null
        });
    return Object.assign(t, {
        phase: "selecting"
    });
}

// `o`: the anchor becomes the active corner.
function swap(s) {
    if (!s.anchor)
        return s;
    return Object.assign({}, s, {
        anchor: s.cursor,
        cursor: s.anchor
    });
}

// `Tab`: select a whole output {x, y, width, height}.
function whole(s, out) {
    return Object.assign({}, s, {
        phase: "selecting",
        anchor: {
            x: out.x,
            y: out.y
        },
        cursor: {
            x: out.x + out.width,
            y: out.y + out.height
        },
        dragging: false
    });
}

// Region shapes (Tab cycles): free, square, 3:4, 16:9 (width / height).
const ASPECTS = [
    {label: "free", ratio: 0},
    {label: "1:1", ratio: 1},
    {label: "3:4", ratio: 3 / 4},
    {label: "16:9", ratio: 16 / 9}
];

// The selection as {x, y, width, height} in whole points, or null (idle, or
// empty). `ratio` (> 0) locks width/height from the anchor: the shorter side
// of the drag grows to fit.
function rect(s, ratio) {
    if (!s.anchor)
        return null;
    let cx = s.cursor.x, cy = s.cursor.y;
    if (ratio > 0) {
        const dx = cx - s.anchor.x, dy = cy - s.anchor.y;
        let w = Math.abs(dx), h = Math.abs(dy);
        if (w / ratio > h)
            h = w / ratio;
        else
            w = h * ratio;
        cx = s.anchor.x + (dx < 0 ? -w : w);
        cy = s.anchor.y + (dy < 0 ? -h : h);
    }
    const x0 = Math.round(Math.min(s.anchor.x, cx));
    const y0 = Math.round(Math.min(s.anchor.y, cy));
    const x1 = Math.round(Math.max(s.anchor.x, cx));
    const y1 = Math.round(Math.max(s.anchor.y, cy));
    if (x1 - x0 < 1 || y1 - y0 < 1)
        return null;
    return {
        x: x0,
        y: y0,
        width: x1 - x0,
        height: y1 - y0
    };
}

// grim -g argument.
function geometry(r) {
    return r.x + "," + r.y + " " + r.width + "x" + r.height;
}

// Overlay keys after FreezeOverlay's own (hjkl nudge, Esc/q cancel).
function regionKey(key, text, ctrl) {
    if (ctrl && (text === "a" || key === Qt.Key_A))
        return "whole";
    if (text === "v")
        return "anchor";
    if (text === "o")
        return "swap";
    if (key === Qt.Key_Backtab)
        return "aspect_prev";
    if (key === Qt.Key_Tab)
        return "aspect";
    if (key === Qt.Key_Return || key === Qt.Key_Enter)
        return "capture";
    if (text === "e" || text === "E")
        return "edit";
    if (text === "m")
        return "mode";
    if (text === "M")
        return "mode_prev";
    if (text === "s" || text === "S")
        return "scroll";
    if (text === "p")
        return "parse";
    if (text === "P")
        return "parse_prev";
    if (text === "r" || text === "R")
        return "restore";
    if (key === Qt.Key_Space)
        return "shelf";
    if (text === "?")
        return "help";
    return "";
}

// Capture modes `m` cycles through. smart: click a window = that window, click
// elsewhere = that output, drag = region.
const MODES = ["smart", "window", "output", "all"];

// What a capture is for (`p` cycles): save the image, or read text / a QR code.
const PURPOSES = ["save", "ocr", "qr"];

function nextPurpose(p, step) {
    const i = PURPOSES.indexOf(p);
    return PURPOSES[((i < 0 ? 0 : i) + step + PURPOSES.length) % PURPOSES.length];
}

function nextMode(mode, step) {
    const i = MODES.indexOf(mode);
    return MODES[((i < 0 ? 0 : i) + step + MODES.length) % MODES.length];
}

// Did a press/release pair move far enough to be a drag (not a click)?
function isDrag(a, b) {
    return !!a && !!b && Math.abs(a.x - b.x) + Math.abs(a.y - b.y) >= 6;
}

// Visible window tiles per output as [{id, x, y, width, height, floating}] in
// global logical points (floating first: they are on top). Floating tiles use
// niri's tile_pos_in_workspace_view. niri 26.04 gives tiled windows no
// position, so columns are laid out from their sizes: the gap comes from a
// column's tile heights against the working area (output height − topInset),
// the first column starts one gap in, and the view scrolls just far enough to
// show the active window's column.
// shortcut: the scroll offset is a guess (niri keeps it private; issue #2381);
// highlights can sit off after manual scrolling. Captures use the window id.
function windowRects(windows, workspaces, outputs, topInset) {
    const out = [];
    for (const o of outputs) {
        const ws = workspaces.find(w => w.output === o.name && w.is_active);
        if (!ws)
            continue;
        const wins = windows.filter(w => w.workspace_id === ws.id && w.layout);
        for (const w of wins) {
            const tp = w.layout.tile_pos_in_workspace_view;
            if (w.is_floating && tp)
                out.push({id: w.id, x: o.x + tp[0], y: o.y + tp[1], width: w.layout.tile_size[0], height: w.layout.tile_size[1], floating: true});
        }
        const cols = {};
        for (const w of wins) {
            const pos = w.layout.pos_in_scrolling_layout;
            if (w.is_floating || !pos)
                continue;
            (cols[pos[0]] = cols[pos[0]] || []).push(w);
        }
        const keys = Object.keys(cols).map(Number).sort((a, b) => a - b);
        if (keys.length === 0)
            continue;
        const H = o.height - topInset;
        const gaps = keys.map(k => {
            const tiles = cols[k];
            const sum = tiles.reduce((a, w) => a + w.layout.tile_size[1], 0);
            return (H - sum) / (tiles.length + 1);
        }).filter(g => g >= 0).sort((a, b) => a - b);
        const g = gaps.length ? gaps[Math.floor(gaps.length / 2)] : 0;
        const widths = keys.map(k => Math.max(...cols[k].map(w => w.layout.tile_size[0])));
        const xs = [];
        let x = g;
        for (const w of widths) {
            xs.push(x);
            x += w + g;
        }
        const activeWin = wins.find(w => w.id === ws.active_window_id);
        const fc = activeWin && activeWin.layout.pos_in_scrolling_layout ? keys.indexOf(activeWin.layout.pos_in_scrolling_layout[0]) : 0;
        const view = Math.max(0, fc >= 0 ? xs[fc] + widths[fc] + g - o.width : 0);
        keys.forEach((k, i) => {
            let y = topInset + g;
            for (const w of cols[k].slice().sort((a, b) => a.layout.pos_in_scrolling_layout[1] - b.layout.pos_in_scrolling_layout[1])) {
                const r = {id: w.id, x: o.x + xs[i] - view, y: o.y + y, width: widths[i], height: w.layout.tile_size[1], floating: false};
                y += r.height + g;
                if (r.x + r.width > o.x && r.x < o.x + o.width)
                    out.push(r);
            }
        });
    }
    return out;
}

// Umbriel: Compositor windows carry their own global rect. Visible windows,
// floating first, clipped to their output (a column scrolled out of view
// would otherwise reach onto the next monitor). Captures use the rect.
function umbrielRects(windows, outputs) {
    const out = [];
    for (const w of windows) {
        const o = outputs.find(o => o.name === w.output);
        if (!o || !w.visible || !w.rect)
            continue;
        const x = Math.max(w.rect.x, o.x), y = Math.max(w.rect.y, o.y);
        const r = {id: w.id, x: x, y: y, width: Math.min(w.rect.x + w.rect.width, o.x + o.width) - x, height: Math.min(w.rect.y + w.rect.height, o.y + o.height) - y, floating: w.is_floating};
        if (r.width > 0 && r.height > 0)
            out.push(r);
    }
    return out.filter(r => r.floating).concat(out.filter(r => !r.floating));
}

// The topmost window rect containing p, or null.
function windowAt(rects, p) {
    return (rects || []).find(r => p.x >= r.x && p.x < r.x + r.width && p.y >= r.y && p.y < r.y + r.height) || null;
}
