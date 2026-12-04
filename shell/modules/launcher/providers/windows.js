.pragma library

.import "../launcher.js" as L

// `!`: open niri windows; Enter focuses.
const provider = {
    name: "windows",
    prefix: ["!"],
    hint: "Switch to a window",
    query: (text, ctx) => L.rank(ctx.windows.map(w => ({
        id: "win:" + w.id,
        title: w.title || w.app_id || "",
        subtitle: w.app_id || "",
        icon: w.app_id || "",
        windowId: w.id
    })), text, it => [it.title, it.subtitle], null, 0, 100),
    activate: (it, mods, ctx) => ctx.focusWindow(it.windowId)
};
