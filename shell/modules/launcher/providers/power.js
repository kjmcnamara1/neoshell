.pragma library

.import "../launcher.js" as L
.import "../../powermenu/powermenu.js" as P

// `@`: session actions (lock, suspend, log out, hibernate, reboot, shut down).
// Enter runs it at once. The action table lives in powermenu.js.
const provider = {
    name: "power",
    prefix: ["@"],
    hint: "Lock, suspend, log out, hibernate, reboot, shut down",
    query: (text, ctx) => {
        const items = P.ACTIONS.map(a => ({id: "power:" + a.id, title: a.title, subtitle: a.argv.join(" "), glyph: a.glyph, argv: a.argv}));
        return text ? L.rank(items, text, it => [it.title, it.id], null, 0, 10) : items;
    },
    activate: (it, mods, ctx) => ctx.exec(it.argv)
};
