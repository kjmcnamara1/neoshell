.pragma library

.import "../launcher.js" as L
.import "../../colorpicker/colorpicker.js" as C

// `#`: colour picker history (ctx.colors: hex strings, newest first). Enter copies
// the hex; `l` lists hex/rgb/hsl to copy one of them.
function item(hex) {
    const c = C.parseHex(hex);
    return {
        id: "color:" + hex,
        title: hex,
        subtitle: C.format(c, "rgb") + " · " + C.format(c, "hsl"),
        glyph: "●",
        glyphColor: hex,
        text: hex
    };
}

const provider = {
    name: "colors",
    prefix: ["#"],
    hint: "Picked colours",
    query: (text, ctx) => {
        const all = (ctx.colors || []).filter(h => C.parseHex(h)).map(item);
        return String(text).trim() ? L.rank(all, text, it => [it.title, it.subtitle], null, 0, 0) : all;
    },
    activate: (it, mods, ctx) => ctx.copy(it.text),
    copyText: it => it.text,
    actions: it => C.FORMATS.map(f => Object.assign({}, it, {
            id: it.id + "#" + f,
            title: C.format(C.parseHex(it.glyphColor), f),
            subtitle: "copy as " + f,
            text: C.format(C.parseHex(it.glyphColor), f)
        }))
};
