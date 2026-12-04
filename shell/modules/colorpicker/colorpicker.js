.pragma library

// Colour formatting for the picker (pure; tests/qml/tst_colorpicker.qml).
// A colour is {r, g, b} with 0–255 integer channels.

const FORMATS = ["hex", "rgb", "hsl"];

function normFormat(f) {
    return FORMATS.indexOf(f) >= 0 ? f : "hex";
}

function nextFormat(f) {
    return FORMATS[(FORMATS.indexOf(normFormat(f)) + 1) % FORMATS.length];
}

// From a QML color (0–1 float channels).
function fromUnit(r, g, b) {
    const c = v => Math.max(0, Math.min(255, Math.round(v * 255)));
    return {
        r: c(r),
        g: c(g),
        b: c(b)
    };
}

function hex2(v) {
    return (v < 16 ? "0" : "") + v.toString(16);
}

function hex(c) {
    return "#" + hex2(c.r) + hex2(c.g) + hex2(c.b);
}

// {h: 0–360, s: 0–100, l: 0–100}, rounded.
function toHsl(c) {
    const r = c.r / 255, g = c.g / 255, b = c.b / 255;
    const max = Math.max(r, g, b), min = Math.min(r, g, b);
    const l = (max + min) / 2;
    const d = max - min;
    let h = 0, s = 0;
    if (d > 0) {
        s = d / (1 - Math.abs(2 * l - 1));
        if (max === r)
            h = ((g - b) / d) % 6;
        else if (max === g)
            h = (b - r) / d + 2;
        else
            h = (r - g) / d + 4;
        h *= 60;
        if (h < 0)
            h += 360;
    }
    return {
        h: Math.round(h) % 360,
        s: Math.round(s * 100),
        l: Math.round(l * 100)
    };
}

function format(c, f) {
    switch (normFormat(f)) {
    case "rgb":
        return "rgb(" + c.r + ", " + c.g + ", " + c.b + ")";
    case "hsl":
        {
            const h = toHsl(c);
            return "hsl(" + h.h + ", " + h.s + "%, " + h.l + "%)";
        }
    default:
        return hex(c);
    }
}

// Newest first, no duplicate hex, at most `max`.
function pushHistory(list, c, max) {
    const key = hex(c);
    const rest = (list || []).filter(e => e !== key);
    return [key].concat(rest).slice(0, max);
}

function parseHex(s) {
    const m = /^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i.exec(s || "");
    return m ? {
        r: parseInt(m[1], 16),
        g: parseInt(m[2], 16),
        b: parseInt(m[3], 16)
    } : null;
}

// Device pixel under a logical point on an output with `scale`, clamped to the
// frame (`w`×`h` device px).
function devicePixel(lx, ly, scale, w, h) {
    return {
        x: Math.max(0, Math.min(w - 1, Math.floor(lx * scale))),
        y: Math.max(0, Math.min(h - 1, Math.floor(ly * scale)))
    };
}
