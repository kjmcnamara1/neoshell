.pragma library

// Pure edit operations for the switcher's edit mode (tested in tst_outputsedit.qml).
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

// Index of the output nearest to output i in direction (dx, dy) (one of ±1, 0),
// by centres; off-axis distance counts double. i itself when none lies that way.
function neighbour(outputs, i, dx, dy, sizes) {
    var centre = function (o) {
        var e = edges(o, sizes);
        return [(e.l + e.r) / 2, (e.t + e.b) / 2];
    };
    var c = centre(outputs[i]), best = i, bestCost = Infinity;
    for (var k = 0; k < outputs.length; k++) {
        if (k === i)
            continue;
        var n = centre(outputs[k]);
        var along = (n[0] - c[0]) * dx + (n[1] - c[1]) * dy;
        var across = Math.abs((n[0] - c[0]) * dy) + Math.abs((n[1] - c[1]) * dx);
        if (along <= 0)
            continue;
        if (along + 2 * across < bestCost) {
            bestCost = along + 2 * across;
            best = k;
        }
    }
    return best;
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

// Focus-at-startup on output i only (again on the same output clears it).
function focus(outputs, i) {
    var out = copy(outputs);
    var on = out[i].focus !== true;
    out.forEach(function (o) { delete o.focus; });
    if (on)
        out[i].focus = true;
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

// Live preview: the `niri msg output` argv lists that take a screen from `from`
// to `to` (both outputs arrays, matched by id). connectors maps id -> connector
// for connected outputs; anything else is skipped. Changed fields are sent, all
// of them when an output comes back on. `keep` (a connector) is never turned
// off: the switcher is drawn on it. With `umbriel` (id -> the [output."<name>"]
// section the generated config uses: the identity, or the connector for
// identical monitors that share one) the argv lists are `umbriel config set
// output."<name>".<key> <toml>` runtime overrides; unsetKeys lists what to drop
// after. Keying an override by a shared identity would hit both monitors.
function previewCommands(from, to, connectors, keep, umbriel) {
    var before = {};
    (from || []).forEach(function (o) {
        before[o.id] = o;
    });
    var cmds = [];
    (to || []).forEach(function (o) {
        var c = connectors[o.id];
        var b = before[o.id];
        if (!c || !b)
            return;
        var cmd = function (args) {
            cmds.push(umbriel ? umbrielSet(umbriel[o.id] || o.id, args) : ["niri", "msg", "output", c].concat(args));
        };
        var on = o.enabled !== false;
        var wasOn = b.enabled !== false;
        if (!on) {
            if (wasOn && c !== keep)
                cmd(["off"]);
            return;
        }
        if (!wasOn)
            cmd(["on"]);
        if (o.mode && (!wasOn || o.mode !== b.mode))
            cmd(["mode", o.mode]);
        if (!wasOn || (o.scale || 1) !== (b.scale || 1))
            cmd(["scale", String(o.scale || 1)]);
        if (!wasOn || (o.transform || "normal") !== (b.transform || "normal"))
            cmd(["transform", o.transform || "normal"]);
        var p = o.position || [0, 0], q = b.position || [0, 0];
        if (!wasOn || p[0] !== q[0] || p[1] !== q[1])
            cmd(["position", "set", "--", String(p[0]), String(p[1])]); // -- : x may be negative
    });
    return cmds;
}

// One niri `output` argv tail as an umbriel runtime override.
function umbrielSet(id, args) {
    var key = "output." + JSON.stringify(id) + ".";
    if (args[0] === "on" || args[0] === "off")
        return ["umbriel", "config", "set", key + "enabled", String(args[0] === "on")];
    if (args[0] === "position") // ["position", "set", "--", x, y]
        return ["umbriel", "config", "set", key + "position", "[" + args[3] + ", " + args[4] + "]"];
    if (args[0] === "scale") // a TOML float: "1" would be an int
        return ["umbriel", "config", "set", key + "scale", args[1].indexOf(".") < 0 ? args[1] + ".0" : args[1]];
    return ["umbriel", "config", "set", key + args[0], JSON.stringify(args[1])];
}

// The override keys a run of umbrielSet argv lists touched, once each.
function unsetKeys(cmds) {
    var seen = {};
    cmds.forEach(function (c) {
        if (c[0] === "umbriel" && c[2] === "set")
            seen[c[3]] = true;
    });
    return Object.keys(seen);
}
