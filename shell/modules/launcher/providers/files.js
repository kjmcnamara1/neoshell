.pragma library

.import "../launcher.js" as L

// `/` or `~`: fd under $HOME (respects .gitignore), debounced, capped at 50, the
// previous search killed when superseded. Enter opens, `y` copies the path,
// Ctrl+Enter opens it in a terminal: a directory as the shell's cwd, a file in
// $VISUAL / $EDITOR (vi).
const LIMIT = 50;

function parse(out, query, home) {
    const items = String(out).split("\n").filter(l => l).map(rel => {
        const path = home + "/" + rel.replace(/\/$/, "");
        const slash = path.lastIndexOf("/");
        const dir = rel.endsWith("/");
        return {
            id: path,
            title: path.slice(slash + 1),
            subtitle: "~" + path.slice(home.length, slash),
            glyph: dir ? "\uf07b" : "\uf15b", // nerd font folder / file
            path: path,
            dir: dir
        };
    });
    return L.rank(items, query, it => [it.title, it.subtitle], null, 0, LIMIT);
}

function argv(query, home) {
    return ["fd", "--ignore-case", "--fixed-strings", "--max-results", String(LIMIT), "--base-directory", home, "--", query];
}

const provider = {
    name: "files",
    prefix: ["/", "~"],
    hint: "Find files in ~",
    debounce: 150,
    query: (text, ctx) => {
        if (!text)
            return [];
        ctx.run("files", argv(text, ctx.home), out => ctx.deliver(parse(out, text, ctx.home)));
        return null;
    },
    activate: (it, mods, ctx) => {
        if (!mods.ctrl)
            ctx.exec(["xdg-open", it.path]);
        else if (it.dir)
            ctx.exec(ctx.terminal.concat(["sh", "-c", 'cd "$1" && exec "${SHELL:-sh}"', "sh", it.path]));
        else
            ctx.exec(ctx.terminal.concat(["sh", "-c", 'exec ${VISUAL:-${EDITOR:-vi}} "$1"', "sh", it.path]));
    },
    copyText: it => it.path
};
