.pragma library

.import "../launcher.js" as L

// `@`: session actions (lock, suspend, log out, hibernate, reboot, shut down).
// Enter runs it at once. Lock goes through logind so whichever locker owns
// the session (neoshell or DMS) answers.
const ACTIONS = [
    {id: "lock", title: "Lock", glyph: "\u{F033E}", argv: ["loginctl", "lock-session"]},
    {id: "suspend", title: "Suspend", glyph: "\u{F04B2}", argv: ["systemctl", "suspend"]},
    {id: "logout", title: "Log out", glyph: "\u{F0343}", argv: ["niri", "msg", "action", "quit", "--skip-confirmation"]},
    {id: "hibernate", title: "Hibernate", glyph: "\u{F0717}", argv: ["systemctl", "hibernate"]},
    {id: "reboot", title: "Reboot", glyph: "\u{F0709}", argv: ["systemctl", "reboot"]},
    {id: "poweroff", title: "Shut down", glyph: "\u{F0425}", argv: ["systemctl", "poweroff"]}
];

const provider = {
    name: "power",
    prefix: ["@"],
    hint: "Lock, suspend, log out, hibernate, reboot, shut down",
    query: (text, ctx) => {
        const items = ACTIONS.map(a => ({id: "power:" + a.id, title: a.title, subtitle: a.argv.join(" "), glyph: a.glyph, argv: a.argv}));
        return text ? L.rank(items, text, it => [it.title, it.id], null, 0, 10) : items;
    },
    activate: (it, mods, ctx) => ctx.exec(it.argv)
};
