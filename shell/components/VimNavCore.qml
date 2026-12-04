import QtQuick
import "vimkeys.js" as VK

// Shared vim key handling (no config dependency, unit-tested; VimNav feeds it
// the configured tables). Call handle(event) from Keys.onPressed of the focused
// item (the text field in INSERT, a key sink in NORMAL). Text surfaces open in
// INSERT; Esc -> NORMAL; close (Esc/q) in NORMAL -> closeRequested().
QtObject {
    id: root

    property bool hasInput: false
    // NORMAL-mode digits build a count; false frees them for bindings (dashboard tab_1…).
    property bool counts: true
    property string mode: "normal"
    property var tables: ({})
    readonly property var normalMatcher: compileSafe(tables.normal)
    readonly property var insertMatcher: compileSafe(tables.insert)
    property var keyState: VK.createState()
    property Timer sequenceTimer: Timer {
        interval: 800
        onTriggered: root.keyState.pending = []
    }

    signal action(string name, int count)
    signal closeRequested

    function compileSafe(table: var): var {
        const m = VK.compile(table || {});
        for (const e of m.errors)
            console.warn("neoshell keys: skipped binding", e);
        return m;
    }

    // Call when the surface opens.
    function reset(): void {
        mode = hasInput ? "insert" : "normal";
        VK.reset(keyState);
    }

    function hint(name: string): string {
        return VK.hint(mode === "insert" ? tables.insert : tables.normal, name);
    }

    function handle(event: var): void {
        const insert = mode === "insert";
        const r = VK.feed(insert ? insertMatcher : normalMatcher, keyState, event, !insert && counts);
        // Pending sequences time out; counts persist until used or cleared.
        if (keyState.pending.length > 0)
            sequenceTimer.restart();
        // NORMAL swallows every key so nothing leaks into hidden inputs.
        event.accepted = r.consumed || !insert;
        if (!r.action)
            return;
        if (r.action === "normal")
            mode = "normal";
        else if (r.action === "insert" && hasInput)
            mode = "insert";
        else if (r.action === "close")
            closeRequested();
        else
            action(r.action, r.count);
    }
}
