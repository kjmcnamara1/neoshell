.pragma library

// Bar focus mode state machine (pure; tested in tests/qml/tst_barnav.qml).
//
// state:  {mode: "idle"}
//       | {mode: "bar",   widget}         a widget is selected, keyboard on the bar
//       | {mode: "popup", widget, item}   that widget's popup is open, an item selected
// ctx:    {popups: [bool]}  one entry per visible widget, in bar order (left,
//         center, right); true when the widget has a popup. `items` is the item
//         count of the open popup.
// step(): returns {state, effect}; effect is null or
//         {type: "activate", widget}           Enter on a widget without popup
//         {type: "activate", widget, item}     Enter on a popup item
//         {type: "adjust", widget, item, delta}  h/l in a popup (delta -1|+1)

const IDLE = Object.freeze({
    mode: "idle"
});

function idle() {
    return IDLE;
}

function clamp(v, n) {
    return Math.max(0, Math.min(v, n - 1));
}

function bar(widget) {
    return {
        mode: "bar",
        widget: widget
    };
}

function popup(widget, item) {
    return {
        mode: "popup",
        widget: widget,
        item: item
    };
}

// `nsh bar focus`: select the first widget (no-op with no widgets).
function focus(ctx) {
    return ctx.popups.length > 0 ? bar(0) : IDLE;
}

// Mouse: open (or, if already open, close) the popup of `widget`.
function toggle(state, widget, ctx) {
    if (state.mode === "popup" && state.widget === widget)
        return IDLE;
    return ctx.popups[widget] ? popup(widget, 0) : state;
}

// Re-fit indices after the widget list or popup items changed.
function normalize(state, ctx) {
    const n = ctx.popups.length;
    if (state.mode === "idle")
        return state;
    if (n === 0)
        return IDLE;
    const w = clamp(state.widget, n);
    if (state.mode === "popup" && ctx.popups[w])
        return popup(w, clamp(state.item, Math.max(1, ctx.items || 0)));
    return bar(w);
}

function step(state, action, ctx) {
    const s = normalize(state, ctx);
    const none = st => ({
        state: st,
        effect: null
    });
    const n = ctx.popups.length;

    if (s.mode === "idle")
        return none(s);

    if (s.mode === "bar") {
        switch (action) {
        case "left":
            return none(bar(clamp(s.widget - 1, n)));
        case "right":
            return none(bar(clamp(s.widget + 1, n)));
        case "first":
            return none(bar(0));
        case "last":
            return none(bar(n - 1));
        case "down":
        case "activate":
            if (ctx.popups[s.widget])
                return none(popup(s.widget, 0));
            return {
                state: s,
                effect: action === "activate" ? {
                    type: "activate",
                    widget: s.widget
                } : null
            };
        case "close":
            return none(IDLE); // the owner drops keyboard focus in idle
        }
        return none(s);
    }

    // popup
    const items = Math.max(0, ctx.items || 0);
    switch (action) {
    case "down":
        return none(popup(s.widget, clamp(s.item + 1, Math.max(1, items))));
    case "up":
        return none(popup(s.widget, clamp(s.item - 1, Math.max(1, items))));
    case "first":
        return none(popup(s.widget, 0));
    case "last":
        return none(popup(s.widget, Math.max(0, items - 1)));
    case "left":
    case "right":
        return items > 0 ? {
            state: s,
            effect: {
                type: "adjust",
                widget: s.widget,
                item: s.item,
                delta: action === "left" ? -1 : 1
            }
        } : none(s);
    case "activate":
        return items > 0 ? {
            state: s,
            effect: {
                type: "activate",
                widget: s.widget,
                item: s.item
            }
        } : none(s);
    case "close":
        return none(bar(s.widget));
    }
    return none(s);
}
