.pragma library

// Dashboard key focus (pure; tests/qml/tst_dashnav.qml).
//
// State: { tab: index into the tab registry, level: "tabs" | "inner" }.
//   "tabs":  the tab strip has focus. h/l (left/right) cycle tabs, tab_1..tab_9
//            pick one, j or Enter (down/activate) enter the tab's content when it
//            has any (ctx.enterable[tab]), Esc/q (close) closes the dashboard.
//   "inner": the tab's own selection has focus. Esc/q leaves to "tabs";
//            tab_N still switches tabs (and lands at "tabs").
// Every other action, at either level, goes to the current tab as
// { type: "key", action, inner } so tabs own keys like t, r, Space, H/L, Tab.
// ctx: { count: number of tabs, enterable: [bool per tab] }.
// step() returns { state, effect }; effect is null or one of
//   { type: "close" }                       close the dashboard
//   { type: "enter" } / { type: "leave" }   the tab gained/lost inner focus
//   { type: "key", action, inner }          for the current tab

function idle() {
    return {
        tab: 0,
        level: "tabs"
    };
}

function clampTab(i, count) {
    if (count <= 0)
        return 0;
    return Math.max(0, Math.min(count - 1, i | 0));
}

function normalize(state, ctx) {
    const tab = clampTab(state ? state.tab : 0, ctx.count);
    const enterable = !!(ctx.enterable && ctx.enterable[tab]);
    return {
        tab: tab,
        level: state && state.level === "inner" && enterable ? "inner" : "tabs"
    };
}

// Jump to a tab (IPC open, overview cards); focus lands on the tab strip.
function select(index, ctx) {
    return {
        tab: clampTab(index, ctx.count),
        level: "tabs"
    };
}

function tabNumber(action) {
    const m = /^tab_([1-9])$/.exec(action);
    return m ? Number(m[1]) - 1 : -1;
}

function step(state, action, ctx) {
    const s = normalize(state, ctx);
    const n = tabNumber(action);
    if (n >= 0)
        return {
            state: n < ctx.count ? select(n, ctx) : s,
            effect: null
        };
    if (s.level === "inner") {
        if (action === "close")
            return {
                state: {
                    tab: s.tab,
                    level: "tabs"
                },
                effect: {
                    type: "leave"
                }
            };
        return {
            state: s,
            effect: {
                type: "key",
                action: action,
                inner: true
            }
        };
    }
    if (action === "close")
        return {
            state: s,
            effect: {
                type: "close"
            }
        };
    if ((action === "left" || action === "right") && ctx.count > 0) {
        const d = action === "left" ? -1 : 1;
        return {
            state: {
                tab: (s.tab + d + ctx.count) % ctx.count,
                level: "tabs"
            },
            effect: null
        };
    }
    if (action === "down" || action === "activate") {
        if (ctx.enterable && ctx.enterable[s.tab])
            return {
                state: {
                    tab: s.tab,
                    level: "inner"
                },
                effect: {
                    type: "enter"
                }
            };
        return {
            state: s,
            effect: null
        };
    }
    return {
        state: s,
        effect: {
            type: "key",
            action: action,
            inner: false
        }
    };
}

// Tab index for an IPC/bar tab id, or -1.
function indexOf(tabs, id) {
    for (let i = 0; i < tabs.length; i++)
        if (tabs[i].id === id)
            return i;
    return -1;
}
