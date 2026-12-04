.pragma library

.import "../launcher.js" as L

// `;`: cliphist history (most recent first). ctx.clip is the helper argv
// (helpers/nsh-clip with cliphist/db baked into its env), or null when cliphist
// is missing. Enter copies, Shift+Enter copies and pastes, dd/x deletes, X wipes.
// Deleting and wiping go through the helper, which prints the new list.

const IMAGE = /^\[\[ binary data (\S+ \S+) (\S+) (\d+x\d+) \]\]$/;

// `cliphist list` output: "id\tpreview" per line. Image previews look like
// "[[ binary data 144 B png 64x40 ]]". -> [{id, preview, isImage, size?, ext?, dims?}]
function parse(out) {
    const items = [];
    for (const line of String(out).split("\n")) {
        const tab = line.indexOf("\t");
        if (tab <= 0 || !/^\d+$/.test(line.slice(0, tab)))
            continue;
        const preview = line.slice(tab + 1);
        const m = IMAGE.exec(preview);
        items.push(m ? {
            id: line.slice(0, tab),
            preview: preview,
            isImage: true,
            size: m[1],
            ext: m[2],
            dims: m[3]
        } : {
            id: line.slice(0, tab),
            preview: preview,
            isImage: false
        });
    }
    return items;
}

// Thumbnail file name: id plus size and dimensions, so an id cliphist reuses
// after a wipe never shows a stale picture.
function thumbName(e) {
    return (e.id + "-" + e.size + "-" + e.dims).replace(/[^0-9A-Za-z.-]/g, "_") + "." + e.ext.replace(/[^0-9A-Za-z]/g, "");
}

function toItem(e) {
    return e.isImage ? {
        id: "clip:" + e.id,
        clipId: e.id,
        title: "image · " + e.ext + " " + e.dims,
        subtitle: e.size,
        thumb: thumbName(e)
    } : {
        id: "clip:" + e.id,
        clipId: e.id,
        title: e.preview,
        subtitle: "",
        glyph: "" // nerd font clipboard
    };
}

// Empty query keeps cliphist's recency order; otherwise fuzzy-ranked.
function filter(entries, query) {
    const items = entries.map(toItem);
    return String(query).trim() ? L.rank(items, query, it => [it.title], null, 0, 0) : items;
}

const MISSING = [{
    id: "clip:missing",
    title: "cliphist not found",
    subtitle: "install it with mise (see mise.toml); clipboard history is off",
    glyph: ""
}];

function run(ctx, args, query) {
    if (!ctx.clip)
        return MISSING;
    ctx.run("clipboard", ctx.clip.concat(args), out => ctx.deliver(filter(parse(out), query)));
    return null;
}

const provider = {
    name: "clipboard",
    prefix: [";"],
    hint: "Clipboard history",
    query: (text, ctx) => run(ctx, ["list"], text),
    activate: (it, mods, ctx) => {
        if (ctx.clip && it.clipId)
            ctx.exec(ctx.clip.concat([mods.paste ? "paste" : "copy", it.clipId]));
    },
    remove: (it, query, ctx) => it.clipId ? run(ctx, ["delete", it.clipId], query) : null,
    wipe: (query, ctx) => run(ctx, ["wipe"], query),
    copyText: it => it.title
};
