.pragma library

.import "../launcher.js" as L

// Desktop entries, fuzzy + frecency ranked. `l` lists the entry's actions.
function item(e) {
    return {id: e.id, title: e.name, subtitle: e.genericName || e.comment || "", icon: e.icon, entry: e};
}

// Ctrl+Enter forces a terminal (also for GUI entries that print to stdout).
function launch(e, ctx, inTerminal) {
    if (e.runInTerminal || inTerminal)
        ctx.exec(ctx.terminal.concat(e.command));
    else
        e.execute();
}

const provider = {
    name: "apps",
    pinnable: true,
    prefix: [""],
    hint: "Search apps",
    query: (text, ctx) => L.rank(ctx.apps.filter(e => !e.noDisplay).map(item), text,
        it => [it.title, it.entry.genericName, (it.entry.keywords || []).join(" "), it.id],
        ctx.frecency, ctx.now, 100),
    activate: (it, mods, ctx) => {
        ctx.launched(it.parent ? it.parent.id : it.id);
        if (it.action)
            it.action.execute();
        else
            launch(it.entry, ctx, mods.ctrl);
    },
    actions: (it, ctx) => (it.entry && it.entry.actions ? Array.from(it.entry.actions) : []).map(a => ({
        id: it.id + "#" + a.id,
        title: a.name,
        subtitle: it.title,
        icon: a.icon || it.icon,
        action: a,
        parent: it
    }))
};
