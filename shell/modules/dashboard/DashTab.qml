import QtQuick

// Base of every dashboard tab. The Dashboard owns focus (dashnav.js); a tab
// reacts to enter()/leave() and to key(action, inner) for everything dashnav
// forwards. `inner` is true while the tab's own selection has the keyboard.
Item {
    property var dash: null
    readonly property bool inner: dash !== null && dash.nav.level === "inner"
    // KeyHints items for this tab: [{ action, label }].
    property var hints: []

    function enter(): void {
    }

    function leave(): void {
    }

    function key(action: string, inner: bool): void {
    }
}
