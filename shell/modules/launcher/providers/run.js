.pragma library

// `>cmd`: run through the login shell; Ctrl+Enter runs it in a terminal.
const provider = {
    name: "run",
    prefix: [">"],
    hint: "Run a command (Ctrl+Enter: in terminal)",
    query: (text, ctx) => text ? [{id: "run", title: text, subtitle: ctx.shell + " -lc", icon: "utilities-terminal", cmd: text}] : [],
    activate: (it, mods, ctx) => {
        const argv = [ctx.shell, "-lc", it.cmd];
        ctx.exec(mods.ctrl ? ctx.terminal.concat(argv) : argv);
    }
};
