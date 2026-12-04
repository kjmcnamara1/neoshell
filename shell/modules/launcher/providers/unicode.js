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
    return scored.slice(0, LIMIT).map(x => ({
        id: "u:" + x[1][0],
        title: x[1][1],
        subtitle: x[1][2] || "U+" + x[1][0].codePointAt(0).toString(16).toUpperCase().padStart(4, "0"),
        glyph: x[1][0],
        char: x[1][0]
    }));
}

const provider = {
    name: "unicode",
    prefix: [":"],
    hint: "Unicode & emoji",
    debounce: 60,
    query: (text, ctx) => search(ctx.unicode, text),
    activate: (it, mods, ctx) => ctx.copy(it.char),
    copyText: it => it.char
};
