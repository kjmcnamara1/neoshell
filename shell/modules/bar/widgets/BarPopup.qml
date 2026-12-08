import QtQuick
import qs.theme

// Base of popup content. The bar's popup window loads it and gives it the
// keyboard: `current` is the selected item, `count` the item count. j/k move,
// Enter activate(i), h/l adjust(i, ∓1). Override key(name, count) to take any
// [keys.normal]/[keys.popup] action first (return true when handled).
// `hints` feed KeyHints; `hasInput`: the popup has a VimTextField (INSERT mode types into it).
Column {
    function activate(i: int): void {
    }

    function adjust(i: int, delta: int): void {
    }

    function key(name: string, count: int): bool {
        return false;
    }

    // Run the header control `id` (see headerIds).
    function headerActivate(id: string): void {
    }

    // Keyboard on the header's controls (BarWindow calls this before key()):
    // k at the top of the body enters the header on its last control (the
    // switch), h/l move between controls, Enter runs one, j (or any
    // jump key) goes back to the body. Returns true when it took the key.
    function headerKey(name: string, times: int): bool {
        if (headerIds.length === 0)
            return false;
        if (hsel < 0) {
            if (name !== "up" || current > 0 || (nav && nav.mode === "insert"))
                return false;
            hsel = headerEntry >= 0 ? Math.min(headerEntry, headerIds.length - 1) : headerIds.length - 1;
            return true;
        }
        if (name === "left" || name === "right")
            hsel = Math.max(0, Math.min(headerIds.length - 1, hsel + (name === "right" ? times : -times)));
        else if (name === "activate")
            headerActivate(hid);
        else if (name === "up")
            return true;
        else if (name === "down" || name === "first" || name === "last" || name === "half_down" || name === "half_up")
            hsel = -1;
        else
            return false;
        return name !== "first" && name !== "last" && name !== "half_down" && name !== "half_up";
    }

    property var widget: null
    property var nav: null // the popup window's VimNavCore (for a VimTextField)
    property int current: 0
    property int count: 0
    property bool hasInput: false
    // Header controls the keyboard can reach, left to right ("toggle" is the
    // switch); `headerLabels` maps an id to its hint. hsel: the selected one, -1 = body.
    property var headerIds: []
    property var headerLabels: ({
            toggle: "on/off"
        })
    property int hsel: -1
    property int headerEntry: -1 // control `k` lands on from the body; -1 = the last
    readonly property string hid: hsel >= 0 && hsel < headerIds.length ? headerIds[hsel] : ""
    readonly property var headerHints: (headerIds.length > 1 ? [
            {
                action: "left",
                label: "move"
            }
        ] : []).concat([
        {
            action: "activate",
            label: headerLabels[hid] ?? "select"
        },
        {
            action: "down",
            label: "back"
        },
        {
            action: "close",
            label: "close"
        }
    ])
    property var hints: [
        {
            action: "down",
            label: "move"
        },
        {
            action: "activate",
            label: "select"
        },
        {
            action: "close",
            label: "close"
        }
    ]

    width: Theme.s(290)
    spacing: 2
    onCountChanged: current = Math.max(0, Math.min(current, count - 1))
    onHeaderIdsChanged: hsel = Math.min(hsel, headerIds.length - 1)
}
