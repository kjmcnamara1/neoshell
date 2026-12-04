.pragma library

// `=expr` (or a bare query that looks like math): qalc -t. Enter copies.
function parse(text, expr) {
    const out = String(text).trim().split("\n").pop() || "";
    return out ? [{id: "calc", title: out, subtitle: "= " + expr + "  ·  Enter copies", icon: "accessories-calculator", value: out}] : [];
}

const provider = {
    name: "calc",
    prefix: ["="],
    hint: "Calculate (qalc)",
    debounce: 60,
    query: (text, ctx) => {
        if (!text)
            return [];
        ctx.run("calc", ["qalc", "-t", text], out => ctx.deliver(parse(out, text)));
        return null;
    },
    activate: (it, mods, ctx) => ctx.copy(it.value),
    copyText: it => it.value
};
