.pragma library

// Pure edit operations for the switcher's edit mode (tested in tst_outputsview.qml).
// Every function returns a new outputs array; `i` is the edited output's index.
.import "outputsview.js" as V

var TRANSFORMS = ["normal", "90", "180", "270", "flipped", "flipped-90", "flipped-180", "flipped-270"];
var SNAP = 24; // logical px

function copy(outputs) {
    return JSON.parse(JSON.stringify(outputs || []));
}

function edges(o, sizes) {
    var s = V.logicalSize(o, sizes);
    var p = o.position || [0, 0];
    return {
        l: p[0],
        t: p[1],
        r: p[0] + s[0],
        b: p[1] + s[1]
    };
}

// Snap one axis: move `lo..hi` so an edge lands on a neighbour edge within SNAP.
function snapAxis(lo, hi, targets) {
    var best = 0, bestDist = SNAP + 1;
    for (var k = 0; k < targets.length; k++) {
        var cands = [targets[k] - lo, targets[k] - hi];
        for (var c = 0; c < 2; c++) {
            if (Math.abs(cands[c]) < bestDist) {
                best = cands[c];
                bestDist = Math.abs(cands[c]);
            }
        }
    }
    return bestDist <= SNAP ? best : 0;
}

// Move output i by (dx, dy); with snap, its edges stick to the other enabled
// outputs' edges when close.
function move(outputs, i, dx, dy, sizes, snap) {
    var out = copy(outputs);
    var o = out[i];
    var p = o.position || [0, 0];
    o.position = [Math.round(p[0] + dx), Math.round(p[1] + dy)];
    if (snap) {
        var e = edges(o, sizes), xs = [], ys = [];
        for (var k = 0; k < out.length; k++) {
            if (k === i || out[k].enabled === false)
                continue;
            var n = edges(out[k], sizes);
            xs.push(n.l, n.r);
            ys.push(n.t, n.b);
        }
        if (dx !== 0)
            o.position[0] += snapAxis(e.l, e.r, xs);
        if (dy !== 0)
            o.position[1] += snapAxis(e.t, e.b, ys);
    }
    return out;
}

// Scale in 0.25 steps, 0.5–4.
function scale(outputs, i, dir) {
    var out = copy(outputs);
    var s = Math.round((Number(out[i].scale) || 1) * 4) / 4 + 0.25 * dir;
    out[i].scale = Math.max(0.5, Math.min(4, s));
    return out;
}

function rotate(outputs, i) {
    var out = copy(outputs);
    var k = TRANSFORMS.indexOf(out[i].transform || "normal");
    out[i].transform = TRANSFORMS[(k + 1) % TRANSFORMS.length];
    return out;
}

function toggle(outputs, i) {
    var out = copy(outputs);
    out[i].enabled = out[i].enabled === false;
    return out;
}

// modes: the output's available modes ("WxH@R"), from the live outputs.
function nextMode(outputs, i, modes) {
    var out = copy(outputs);
    if (!modes || modes.length === 0)
        return out;
    var k = modes.indexOf(out[i].mode);
    out[i].mode = modes[(k + 1) % modes.length];
    return out;
}
