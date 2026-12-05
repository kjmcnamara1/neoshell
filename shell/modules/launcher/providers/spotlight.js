.pragma library

// Spotlight default mode (`[launcher] spotlight = true`): nothing listed until
// you type, then the best few hits of each `[launcher] spotlightSources`
// provider (apps, windows, files by default), in that order. Each item keeps
// its source so Enter / l / y behave as in that provider's own mode.
const PER_SOURCE = 6;

function make(sources) {
    const tag = (p, items) => (items || []).slice(0, PER_SOURCE).map(it => Object.assign({}, it, {
        source: p.name,
        subtitle: (it.subtitle ? it.subtitle + "  ·  " : "") + p.name
    }));
    const sourceOf = it => sources.find(p => p.name === it.source) || null;
    return {
        name: "spotlight",
        prefix: [""],
        hint: "Search " + sources.map(p => p.name).join(", "),
        debounce: 80,
        query: (text, ctx) => {
            if (!text)
                return [];
            const parts = {};
            const merged = () => sources.reduce((acc, p) => acc.concat(parts[p.name] || []), []);
            let pending = false;
            for (const p of sources) {
                const sub = Object.assign({}, ctx, {
                    deliver: items => {
                        parts[p.name] = tag(p, items);
                        ctx.deliver(merged());
                    }
                });
                const r = p.query(text, sub);
                if (r === null)
                    pending = true;
                else
                    parts[p.name] = tag(p, r);
            }
            if (pending)
                ctx.deliver(merged()); // show sync hits now; async ones re-deliver
            return pending ? null : merged();
        },
        activate: (it, mods, ctx) => {
            const p = sourceOf(it);
            if (p)
                p.activate(it, mods, ctx);
        },
        actions: (it, ctx) => {
            const p = sourceOf(it);
            return p && p.actions ? p.actions(it, ctx) : [];
        },
        copyText: it => {
            const p = sourceOf(it);
            return p && p.copyText ? p.copyText(it) : it.title;
        }
    };
}
