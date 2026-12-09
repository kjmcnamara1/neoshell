.pragma library

.import "../launcher.js" as L

// `?`: niri binds with a hotkey-overlay-title (helpers/nsh-niri-binds), or
// every umbriel bind (umbrielBinds). Enter triggers the bind's action through
// the same argv.
const provider = {
    name: "keys",
    prefix: ["?"],
    hint: "keybinds",
    query: (text, ctx) => L.rank(ctx.binds.map(b => ({
        id: "key:" + b.key,
        title: b.title,
        subtitle: b.key,
        glyph: "\uf11c", // nerd font keyboard
        argv: b.argv
    })), text, it => [it.title, it.subtitle], null, 0, 200),
    activate: (it, mods, ctx) => {
        if (it.argv && it.argv.length)
            ctx.exec(it.argv);
    }
};

// `umbriel config get keybinds` ({key: "action args" | {action, ...}}) as
// [{key, title, argv}]. umbriel binds carry no title, so the action is the title.
// shortcut: args are split on spaces (no quoting); fine for the shipped actions.
function umbrielBinds(map) {
    return Object.keys(map || {}).map(key => {
        const v = map[key];
        const action = (typeof v === "string" ? v : v.action || "").trim();
        const spawn = /^spawn\s+(.*)$/.exec(action);
        return {
            key: key,
            title: action,
            argv: spawn ? ["sh", "-c", spawn[1]] : ["umbriel", "msg"].concat(action.split(/\s+/))
        };
    }).filter(b => b.title !== "");
}
