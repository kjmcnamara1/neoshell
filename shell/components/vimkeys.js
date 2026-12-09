.pragma library

// Vim-style key engine shared by every neoshell surface (pure; unit-tested in
// tests/qml/tst_vimkeys.qml). A table maps action names to lists of key specs:
// a chord is "j", "G", "?", "Ctrl+d", "Shift+Tab", "Return"; a sequence is
// chords separated by spaces ("g g").

const NAMED = {
    "Return": [Qt.Key_Return, Qt.Key_Enter],
    "Enter": [Qt.Key_Return, Qt.Key_Enter],
    "Escape": [Qt.Key_Escape],
    "Tab": [Qt.Key_Tab],
    "Backtab": [Qt.Key_Backtab],
    "Up": [Qt.Key_Up],
    "Down": [Qt.Key_Down],
    "Left": [Qt.Key_Left],
    "Right": [Qt.Key_Right],
    "Home": [Qt.Key_Home],
    "End": [Qt.Key_End],
    "PageUp": [Qt.Key_PageUp],
    "PageDown": [Qt.Key_PageDown],
    "Space": [Qt.Key_Space],
    "BackSpace": [Qt.Key_Backspace],
    "Delete": [Qt.Key_Delete]
};

const DISPLAY = {
    "Down": "↓",
    "Up": "↑",
    "Left": "←",
    "Right": "→",
    "Return": "↵",
    "Enter": "↵",
    "Escape": "Esc",
    "Space": "Spc",
    "BackSpace": "BS"
};

const MODIFIER_KEYS = [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_AltGr, Qt.Key_CapsLock, Qt.Key_NumLock];

function parseChord(spec) {
    const c = {
        keys: null,
        text: null,
        ctrl: false,
        alt: false,
        meta: false,
        shift: false
    };
    let key = spec;
    if (spec.length > 1 && spec.indexOf("+") > 0) {
        const parts = spec.split("+");
        key = parts.pop();
        if (key === "") // "Ctrl++"
            key = "+";
        for (const m of parts) {
            if (m === "Ctrl")
                c.ctrl = true;
            else if (m === "Alt")
                c.alt = true;
            else if (m === "Shift")
                c.shift = true;
            else if (m === "Super" || m === "Meta")
                c.meta = true;
            else
                throw new Error("unknown modifier '" + m + "' in key spec '" + spec + "'");
        }
    }
    if (key === "Tab" && c.shift) {
        c.keys = [Qt.Key_Backtab, Qt.Key_Tab];
    } else if (NAMED[key]) {
        c.keys = NAMED[key];
    } else if (key.length === 1) {
        if (c.shift)
            throw new Error("Shift+" + key + ": write the typed character instead, e.g. '" + key.toUpperCase() + "'");
        c.text = key;
        // "Alt+H": an upper-case letter under a modifier means Shift is held too.
        if ((c.ctrl || c.alt || c.meta) && key !== key.toLowerCase())
            c.shift = true;
    } else {
        throw new Error("unknown key '" + key + "' in key spec '" + spec + "'");
    }
    return c;
}

function parseSpec(spec) {
    if (typeof spec !== "string" || spec.trim() === "")
        throw new Error("key spec must be a non-empty string, got " + JSON.stringify(spec));
    return spec.trim().split(/\s+/).map(parseChord);
}

// Bad specs are skipped and reported in `errors`, so one typo cannot disable
// the rest of a mode (and with it the way to close an exclusive surface).
function compile(table) {
    const bindings = [];
    const errors = [];
    for (const action in table) {
        const specs = Array.isArray(table[action]) ? table[action] : [table[action]];
        for (const spec of specs) {
            try {
                bindings.push({
                    action: action,
                    seq: parseSpec(spec)
                });
            } catch (e) {
                errors.push(action + ": " + e.message);
            }
        }
    }
    return {
        bindings: bindings,
        errors: errors
    };
}

function createState() {
    return {
        pending: [],
        count: 0
    };
}

function reset(st) {
    st.pending = [];
    st.count = 0;
}

function mods(ev) {
    const m = ev.modifiers;
    return {
        ctrl: (m & Qt.ControlModifier) !== 0,
        alt: (m & Qt.AltModifier) !== 0,
        meta: (m & Qt.MetaModifier) !== 0,
        shift: (m & Qt.ShiftModifier) !== 0
    };
}

function chordMatches(c, ev) {
    const m = mods(ev);
    if (c.ctrl !== m.ctrl || c.alt !== m.alt || c.meta !== m.meta)
        return false;
    if (c.keys) {
        if (c.keys.indexOf(ev.key) < 0)
            return false;
        // Backtab already implies Shift; otherwise Shift must match the spec.
        return ev.key === Qt.Key_Backtab || c.shift === m.shift;
    }
    if (c.ctrl || c.alt || c.meta) {
        // Text is a control char under Ctrl; compare the key code instead.
        return ev.key === c.text.toUpperCase().charCodeAt(0) && c.shift === m.shift;
    }
    // Plain printable: the produced character decides (G, ?, + need Shift).
    return ev.text === c.text;
}

function seqMatches(seq, events) {
    if (events.length > seq.length)
        return false;
    for (let i = 0; i < events.length; i++)
        if (!chordMatches(seq[i], events[i]))
            return false;
    return true;
}

function copyEvent(ev) {
    return {
        key: ev.key,
        text: ev.text,
        modifiers: ev.modifiers
    };
}

const NONE = {
    action: null,
    count: 0,
    consumed: false
};

// Feed one key event. countEnabled: digits build a count (NORMAL mode only).
// Returns {action: string|null, count: int, consumed: bool}.
function feed(matcher, st, ev, countEnabled) {
    if (MODIFIER_KEYS.indexOf(ev.key) >= 0)
        return NONE;
    const m = mods(ev);
    const plain = !m.ctrl && !m.alt && !m.meta;
    if (countEnabled && st.pending.length === 0 && plain && /^[0-9]$/.test(ev.text) && (ev.text !== "0" || st.count > 0)) {
        st.count = st.count * 10 + Number(ev.text);
        return {
            action: null,
            count: 0,
            consumed: true
        };
    }
    const events = st.pending.concat([copyEvent(ev)]);
    let exact = null;
    let longer = false;
    for (const b of matcher.bindings) {
        if (!seqMatches(b.seq, events))
            continue;
        if (b.seq.length === events.length) {
            if (!exact)
                exact = b;
        } else {
            longer = true;
        }
    }
    if (exact) {
        const count = st.count || 1;
        reset(st);
        return {
            action: exact.action,
            count: count,
            consumed: true
        };
    }
    if (longer) {
        st.pending = events;
        return {
            action: null,
            count: 0,
            consumed: true
        };
    }
    const hadPending = st.pending.length > 0;
    const count = st.count;
    reset(st);
    if (!hadPending)
        return NONE;
    // A failed sequence: the current key may still be a binding on its own
    // (keeping a count typed before the sequence, as in 3dj).
    st.count = count;
    return feed(matcher, st, ev, countEnabled);
}

function displaySpec(spec) {
    return spec.trim().split(/\s+/).map(function (chord) {
        if (chord.length > 1 && chord.indexOf("+") > 0) {
            const parts = chord.split("+");
            const key = parts.pop() || "+";
            const pre = parts.map(function (p) {
                return {
                    "Ctrl": "C-",
                    "Alt": "A-",
                    "Shift": "S-",
                    "Super": "M-",
                    "Meta": "M-"
                }[p] || "";
            }).join("");
            return pre + (DISPLAY[key] || key);
        }
        return DISPLAY[chord] || chord;
    }).join("");
}

function hint(table, action) {
    const specs = table && table[action];
    if (!specs || specs.length === 0)
        return "";
    return specs.map(displaySpec).join("/");
}
