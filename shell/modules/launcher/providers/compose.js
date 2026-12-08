.pragma library

.import "../launcher.js" as L

// `+`: Compose key sequences (helpers/nsh-compose: {char, name, kind, seqs}).
// Empty query lists them all (pins first); the query matches the description,
// the keys (`'a`, `oc`) or the kind (currency, math, letter, ...). Enter copies
// the character.
function item(e) {
    return {
        id: "c:" + e.char,
        title: e.name,
        subtitle: "Compose  " + e.seqs.map(s => s.join(" ")).join("   ·   "),
        glyph: e.char,
        char: e.char,
        keys: e.seqs.map(s => s.join("")).join("  "),
        kind: e.kind
    };
}

const provider = {
    name: "compose",
    prefix: ["+"],
    hint: "Compose key",
    debounce: 40,
    pinnable: true,
    query: (text, ctx) => L.rank(ctx.compose.map(item), text, it => [it.title, it.keys, it.char, it.kind], null, 0, 0),
    activate: (it, mods, ctx) => ctx.copy(it.char),
    copyText: it => it.char
};
