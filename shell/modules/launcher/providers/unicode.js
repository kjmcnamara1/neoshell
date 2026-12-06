.pragma library

.import "../launcher.js" as L

// `:name`: characters and emoji from shell/data/unicode.json ([char, name, keywords?]).
// Enter copies the character.
const LIMIT = 60;

function search(entries, text) {
    const q = String(text).trim();
    if (!q)
        return [];
    const scored = [];
    for (const e of entries) {
        const s = L.fuzzyFields(q, [e[1], e[2]]);
        if (s >= 0)
            scored.push([s, e]);
    }
    scored.sort((a, b) => b[0] - a[0]);
    return scored.slice(0, LIMIT).map(x => item(x[1]));
}

function item(e) {
    return {
        id: "u:" + e[0],
        title: e[1],
        subtitle: e[2] || "U+" + e[0].codePointAt(0).toString(16).toUpperCase().padStart(4, "0"),
        glyph: e[0],
        char: e[0]
    };
}

// Empty query: the pinned characters (the launcher puts them in pin order).
function pinned(entries, pins) {
    const want = new Set(pins);
    return want.size === 0 ? [] : entries.filter(e => want.has("u:" + e[0])).map(item);
}

const provider = {
    name: "unicode",
    prefix: [":"],
    hint: "Unicode & emoji",
    debounce: 60,
    pinnable: true,
    query: (text, ctx) => String(text).trim() ? search(ctx.unicode, text) : pinned(ctx.unicode, ctx.pins),
    activate: (it, mods, ctx) => ctx.copy(it.char),
    copyText: it => it.char
};
