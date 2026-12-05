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

    property var widget: null
    property var nav: null // the popup window's VimNavCore (for a VimTextField)
    property int current: 0
    property int count: 0
    property bool hasInput: false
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

    width: Theme.s(320)
    spacing: 2
    onCountChanged: current = Math.max(0, Math.min(current, count - 1))
}
