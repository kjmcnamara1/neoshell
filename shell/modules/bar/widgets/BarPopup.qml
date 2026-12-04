import QtQuick

// Base of popup content. The bar's popup window loads it and drives it:
// `current` is the keyboard-selected item (barnav), `count` its item count.
// Override activate(i) and, for sliders, adjust(i, delta). `hints` feed KeyHints.
Column {
    function activate(i: int): void {
    }

    function adjust(i: int, delta: int): void {
    }

    property var widget: null
    property int current: -1
    property int count: 0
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
            label: "back"
        }
    ]

    width: 320
    spacing: 2
}
