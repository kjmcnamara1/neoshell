.pragma library

// Power menu logic (pure; tests/qml/tst_powermenu.qml). Also the one table of
// session actions: the launcher's `@` provider lists the same ACTIONS.
// Lock goes through logind so whichever locker owns the session (neoshell or
// DMS) answers.

const ACTIONS = [
    {id: "lock", title: "Lock", glyph: "\u{F033E}", argv: ["loginctl", "lock-session"]},
    {id: "suspend", title: "Suspend", glyph: "\u{F04B2}", argv: ["systemctl", "suspend"]},
    {id: "logout", title: "Log out", glyph: "\u{F0343}", argv: ["sh", "-c", 'if [ -n "$NIRI_SOCKET" ]; then exec niri msg action quit --skip-confirmation; else exec umbriel msg session-quit skip-confirmation; fi']},
    {id: "hibernate", title: "Hibernate", glyph: "\u{F0717}", argv: ["systemctl", "hibernate"]},
    {id: "reboot", title: "Reboot", glyph: "\u{F0709}", argv: ["systemctl", "reboot"]},
    {id: "poweroff", title: "Shut down", glyph: "\u{F0425}", argv: ["systemctl", "poweroff"]}
];

// The configured ids that exist, in config order, without duplicates.
function actions(ids) {
    const out = [];
    for (const id of ids || []) {
        const a = ACTIONS.find(x => x.id === id);
        if (a && out.indexOf(a) < 0)
            out.push(a);
    }
    return out;
}

// state = { index, holding }  (holding = id whose key/button is held, or "")
function initial(list, def) {
    return {
        index: Math.max(0, list.findIndex(a => a.id === def)),
        holding: ""
    };
}

// Move by delta, wrapping. Any move cancels a hold.
function move(state, list, delta) {
    const n = list.length;
    if (n === 0)
        return state;
    return {
        index: ((state.index + delta) % n + n) % n,
        holding: ""
    };
}

function jump(state, list, index) {
    if (index < 0 || index >= list.length)
        return state;
    return {
        index: index,
        holding: index === state.index ? state.holding : ""
    };
}

// Press on action `index` (Enter: the selected one; an accelerator or click:
// its own). Returns { state, run }: run is the action to run now, or null.
// Actions in `holdIds` start a hold instead; complete() runs them once the
// hold has lasted long enough, release() cancels.
function press(state, list, index, holdIds) {
    const a = list[index];
    if (!a)
        return {state: state, run: null};
    if ((holdIds || []).indexOf(a.id) >= 0)
        return {state: {index: index, holding: a.id}, run: null};
    return {state: {index: index, holding: ""}, run: a};
}

function pressId(state, list, id, holdIds) {
    return press(state, list, list.findIndex(a => a.id === id), holdIds);
}

function release(state) {
    return {index: state.index, holding: ""};
}

// The hold finished: run the held action (if it is still the selected one).
function complete(state, list) {
    const a = list[state.index];
    if (!a || state.holding !== a.id)
        return {state: release(state), run: null};
    return {state: release(state), run: a};
}
