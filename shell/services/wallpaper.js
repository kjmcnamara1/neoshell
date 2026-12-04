.pragma library

// Pure wallpaper listing / choice logic (unit-tested in tests/qml/tst_wallpaper.qml).

const IMAGE_EXT = ["jpg", "jpeg", "png", "webp", "bmp", "gif", "avif", "jxl", "tif", "tiff"];

function isImage(path) {
    const m = /\.([^./]+)$/.exec(path);
    return m !== null && IMAGE_EXT.indexOf(m[1].toLowerCase()) >= 0;
}

function expandHome(path, home) {
    if (path === "~")
        return home;
    return path.startsWith("~/") ? home + path.slice(1) : path;
}

function stripSlash(dir) {
    return dir.length > 1 ? dir.replace(/\/+$/, "") : dir;
}

// Natural, case-insensitive order ("2" before "10").
// (QML's JS engine ignores localeCompare's numeric option.)
function compareNatural(a, b) {
    const ta = a.toLowerCase().match(/\d+|\D+/g) || [];
    const tb = b.toLowerCase().match(/\d+|\D+/g) || [];
    for (let i = 0; i < Math.min(ta.length, tb.length); i++) {
        const x = ta[i], y = tb[i];
        if (x === y)
            continue;
        const nx = /^\d/.test(x), ny = /^\d/.test(y);
        if (nx && ny && Number(x) !== Number(y))
            return Number(x) - Number(y);
        return x < y ? -1 : 1;
    }
    return ta.length - tb.length || (a < b ? -1 : a > b ? 1 : 0);
}

// `find` output (one path per line) -> ordered, de-duplicated image list:
// the theme's backgrounds first, then each user dir in config order; each group
// sorted naturally. Paths outside every root are dropped.
function order(listing, themeBgDir, dirs) {
    const roots = (themeBgDir ? [themeBgDir] : []).concat(dirs).map(stripSlash);
    const groups = roots.map(() => []);
    for (const line of listing.split("\n")) {
        const p = line.trim();
        if (p === "" || !isImage(p))
            continue;
        const g = roots.findIndex(r => p.startsWith(r + "/"));
        if (g >= 0)
            groups[g].push(p);
    }
    const seen = {};
    const out = [];
    for (const g of groups) {
        g.sort(compareNatural);
        for (const p of g) {
            if (!seen[p]) {
                seen[p] = true;
                out.push(p);
            }
        }
    }
    return out;
}

// Wallpaper for an output: its own choice, else the configured default, else
// the first listed image, else "".
function resolve(chosen, output, fallback, list) {
    const c = chosen && typeof chosen === "object" ? chosen[output] : undefined;
    if (typeof c === "string" && c !== "")
        return c;
    if (fallback)
        return fallback;
    return list.length > 0 ? list[0] : "";
}

// Map with path set for the given outputs (all of them, or one).
function assign(chosen, outputs, path) {
    const next = Object.assign({}, chosen && typeof chosen === "object" ? chosen : {});
    for (const o of outputs)
        next[o] = path;
    return next;
}

// Neighbour of `current` in list, wrapping; current not listed -> first/last.
function step(list, current, delta) {
    const n = list.length;
    if (n === 0)
        return "";
    const i = list.indexOf(current);
    if (i < 0)
        return delta >= 0 ? list[0] : list[n - 1];
    return list[(((i + delta) % n) + n) % n];
}

// Random entry other than current when possible. rnd in [0,1).
function pick(list, current, rnd) {
    const others = list.filter(p => p !== current);
    const pool = others.length > 0 ? others : list;
    return pool.length === 0 ? "" : pool[Math.min(pool.length - 1, Math.floor(rnd * pool.length))];
}

function clamp(i, n) {
    return n <= 0 ? 0 : Math.max(0, Math.min(n - 1, i));
}

// Absolute path -> file:// URL; escapes each segment so '#', '?', '%', '[' in
// file names survive.
function fileUrl(path) {
    if (!path)
        return "";
    if (!path.startsWith("/"))
        return path;
    return "file://" + path.split("/").map(encodeURIComponent).join("/");
}
