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

// The selection as {x, y, width, height} in whole points, or null (idle, or empty).
function rect(s) {
    if (!s.anchor)
        return null;
    const x0 = Math.round(Math.min(s.anchor.x, s.cursor.x));
    const y0 = Math.round(Math.min(s.anchor.y, s.cursor.y));
    const x1 = Math.round(Math.max(s.anchor.x, s.cursor.x));
    const y1 = Math.round(Math.max(s.anchor.y, s.cursor.y));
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

// Region-mode keys after the overlay's own (nudge/cancel).
function regionKey(key, text) {
    if (text === "v" || key === Qt.Key_Space)
        return "anchor";
    if (text === "o")
        return "swap";
    if (key === Qt.Key_Tab)
        return "whole";
    if (key === Qt.Key_Return || key === Qt.Key_Enter)
        return "capture";
    if (text === "e")
        return "edit";
    return "";
}
