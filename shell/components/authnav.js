.pragma library

// NORMAL-mode navigation of the auth screens (lock, greeter). Pure; tested in
// tests/qml/tst_auth.qml.
//
// rows: names top to bottom, e.g. ["user", "session", "password", "power"]
// (lock: ["password", "power"]). j/k move rows, h/l change the row's value
// (user/session cycle, power picks an action), Enter acts: password/user/
// (user: edit the name, session: open the session list, password: log in),
// a power action asks to confirm, the
// same action again runs it.
//
// nav = { row: 0, power: 0, confirm: "" }  (confirm = action awaiting Enter)
// Every function returns { nav, effect } where effect is one of
//   null | {type: "insert"} | {type: "cycle", row, delta}
//   | {type: "confirm", action} | {type: "power", action}

function initial(rows, startRow) {
    const i = rows.indexOf(startRow);
    return {
        row: i < 0 ? 0 : i,
        power: 0,
        confirm: ""
    };
}

function rowName(nav, rows) {
    return rows[Math.max(0, Math.min(rows.length - 1, nav.row))] || "";
}

function move(nav, rows, delta) {
    const row = Math.max(0, Math.min(rows.length - 1, nav.row + delta));
    return {
        nav: Object.assign({}, nav, {
            row: row,
            confirm: ""
        }),
        effect: null
    };
}

function change(nav, rows, delta, actions) {
    const name = rowName(nav, rows);
    if (name === "power") {
        const n = actions.length;
        if (n === 0)
            return {
                nav: nav,
                effect: null
            };
        return {
            nav: Object.assign({}, nav, {
                power: ((nav.power + delta) % n + n) % n,
                confirm: ""
            }),
            effect: null
        };
    }
    if (name === "user" || name === "session")
        return {
            nav: Object.assign({}, nav, {
                confirm: ""
            }),
            effect: {
                type: "cycle",
                row: name,
                delta: delta
            }
        };
    return {
        nav: nav,
        effect: null
    };
}

function activate(nav, rows, actions) {
    const name = rowName(nav, rows);
    if (name === "power") {
        const action = actions[nav.power];
        if (!action)
            return {
                nav: nav,
                effect: null
            };
        if (nav.confirm === action)
            return {
                nav: Object.assign({}, nav, {
                    confirm: ""
                }),
                effect: {
                    type: "power",
                    action: action
                }
            };
        return {
            nav: Object.assign({}, nav, {
                confirm: action
            }),
            effect: {
                type: "confirm",
                action: action
            }
        };
    }
    const cleared = Object.assign({}, nav, {
        confirm: ""
    });
    if (name === "user")
        return {
            nav: cleared,
            effect: {
                type: "edit",
                row: "user"
            }
        };
    if (name === "session")
        return {
            nav: cleared,
            effect: {
                type: "menu",
                row: "session"
            }
        };
    if (name === "password")
        return {
            nav: cleared,
            effect: {
                type: "submit"
            }
        };
    const pw = rows.indexOf("password");
    return {
        nav: Object.assign({}, cleared, {
            row: pw < 0 ? nav.row : pw
        }),
        effect: {
            type: "insert"
        }
    };
}

// Mouse: hovering a row selects it like j/k would (a pending confirm on another
// power action is dropped). `power` (optional) points at one power action.
function point(nav, rows, name, power) {
    const row = rows.indexOf(name);
    if (row < 0)
        return nav;
    const p = power === undefined ? nav.power : power;
    return Object.assign({}, nav, {
        row: row,
        power: p,
        confirm: name === "power" && p === nav.power ? nav.confirm : ""
    });
}

// Esc in NORMAL: drops a pending confirm. handled=false means the surface
// decides (polkit cancels, lock ignores).
function cancel(nav) {
    if (nav.confirm !== "")
        return {
            nav: Object.assign({}, nav, {
                confirm: ""
            }),
            handled: true
        };
    return {
        nav: nav,
        handled: false
    };
}

// argv per power action. Mock mode logs these instead of running them.
function powerArgv(action) {
    switch (action) {
    case "suspend":
        return ["systemctl", "suspend"];
    case "reboot":
        return ["systemctl", "reboot"];
    case "poweroff":
        return ["systemctl", "poweroff"];
    default:
        return [];
    }
}

function powerLabel(action) {
    return ({
            suspend: "Suspend",
            reboot: "Reboot",
            poweroff: "Power off"
        })[action] || action;
}
