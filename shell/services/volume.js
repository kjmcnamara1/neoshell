.pragma library

// Volume `cur` (0..1) moved by `percent` points, clamped to 0..1 and rounded to
// whole percent so up 5 then down 5 lands exactly where it started.
function step(cur, percent) {
    return Math.min(1, Math.max(0, Math.round(cur * 100 + percent) / 100));
}
