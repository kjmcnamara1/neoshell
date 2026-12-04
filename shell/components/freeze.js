.pragma library

// Shared by FreezeOverlay and its users (pure; tests/qml/tst_freeze.qml): output
// geometry in global logical points, and the overlay's own keys.

// Bounding box of outputs [{x, y, width, height}].
function bounds(outs) {
    if (!outs.length)
        return null;
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    for (const o of outs) {
        x0 = Math.min(x0, o.x);
        y0 = Math.min(y0, o.y);
        x1 = Math.max(x1, o.x + o.width);
        y1 = Math.max(y1, o.y + o.height);
    }
    return {
        x: x0,
        y: y0,
        width: x1 - x0,
        height: y1 - y0
    };
}

// The output containing point p, else the first.
function outputAt(outs, p) {
    for (const o of outs)
        if (p.x >= o.x && p.x < o.x + o.width && p.y >= o.y && p.y < o.y + o.height)
            return o;
    return outs.length ? outs[0] : null;
}

// hjkl → a nudge; `text` is the event text (case carries Shift), so plainStep is
// for hjkl and shiftStep for HJKL. Each overlay user picks its own steps.
const DIRS = {
    h: [-1, 0],
    j: [0, 1],
    k: [0, -1],
    l: [1, 0]
};

function nudgeKey(text, plainStep, shiftStep) {
    const lower = text.toLowerCase();
    const d = DIRS[lower];
    if (!d || text.length !== 1)
        return null;
    const step = text === lower ? plainStep : shiftStep;
    return {
        cmd: "nudge",
        dx: d[0] * step,
        dy: d[1] * step
    };
}

const ARROWS = {};
ARROWS[Qt.Key_Left] = "h";
ARROWS[Qt.Key_Down] = "j";
ARROWS[Qt.Key_Up] = "k";
ARROWS[Qt.Key_Right] = "l";

// Shared by FreezeOverlay: hjkl/arrows nudge (Shift = the other step), Escape/q cancels.
function overlayKey(key, text, shift, plainStep, shiftStep) {
    if (key === Qt.Key_Escape || text === "q")
        return {
            cmd: "cancel"
        };
    const arrow = ARROWS[key];
    if (arrow)
        return nudgeKey(shift ? arrow.toUpperCase() : arrow, plainStep, shiftStep);
    return nudgeKey(text, plainStep, shiftStep);
}

