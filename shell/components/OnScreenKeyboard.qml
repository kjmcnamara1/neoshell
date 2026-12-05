pragma ComponentBehavior: Bound

import QtQuick
import qs.theme

// Touch/mouse keyboard for the auth screens (no keyboard attached). Types into
// `target` (a TextInput) at its cursor; Enter emits entered(), the hide key
// closeRequested(). ⇧ is one-shot (double tap locks), ?123 switches to symbols.
Rectangle {
    id: root

    property var target: null
    property bool shift: false
    property bool shiftLock: false
    property bool symbols: false
    readonly property var letters: [["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"], ["a", "s", "d", "f", "g", "h", "j", "k", "l"], ["⇧", "z", "x", "c", "v", "b", "n", "m", "⌫"], ["?123", "space", "⏎", "hide"]]
    readonly property var syms: [["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"], ["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""], ["#", ".", ",", "?", "!", "'", "%", "*", "+", "⌫"], ["abc", "space", "⏎", "hide"]]
    readonly property real keyW: Math.floor((width - 24 - 9 * 6) / 10)

    signal entered
    signal closeRequested

    function press(k: string): void {
        const t = target;
        if (k === "⇧") {
            if (shift && !shiftLock)
                shiftLock = true;
            else {
                shift = !shift;
                shiftLock = false;
            }
            return;
        }
        if (k === "?123" || k === "abc") {
            symbols = !symbols;
            return;
        }
        if (k === "hide")
            return closeRequested();
        if (k === "⏎")
            return entered();
        if (!t || t.readOnly)
            return;
        if (k === "⌫") {
            if (t.selectedText !== "")
                t.remove(t.selectionStart, t.selectionEnd);
            else if (t.cursorPosition > 0)
                t.remove(t.cursorPosition - 1, t.cursorPosition);
            return;
        }
        const ch = k === "space" ? " " : shift ? k.toUpperCase() : k;
        if (t.selectedText !== "")
            t.remove(t.selectionStart, t.selectionEnd);
        t.insert(t.cursorPosition, ch);
        if (shift && !shiftLock)
            shift = false;
    }

    width: 640
    height: col.implicitHeight + 24
    radius: 18
    color: Qt.alpha(Theme.bg, 0.92)
    border.color: Qt.alpha(Theme.fg, 0.15)

    // Taps must not take focus from the field being typed into.
    MouseArea {
        anchors.fill: parent
    }

    Column {
        id: col

        anchors.centerIn: parent
        spacing: 6

        Repeater {
            model: root.symbols ? root.syms : root.letters

            Row {
                id: keyRow

                required property var modelData

                anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
                spacing: 6

                Repeater {
                    model: keyRow.modelData

                    Rectangle {
                        id: key

                        required property string modelData
                        readonly property bool wide: modelData === "space"
                        readonly property bool special: ["⇧", "⌫", "?123", "abc", "⏎", "hide"].indexOf(modelData) >= 0

                        width: wide ? root.keyW * 5 + 24 : special ? root.keyW * 1.5 : root.keyW
                        height: 46
                        radius: 10
                        color: keyMouse.pressed ? Qt.alpha(Theme.primary, 0.5) : modelData === "⇧" && root.shift ? Qt.alpha(Theme.primary, root.shiftLock ? 0.6 : 0.3) : modelData === "⏎" ? Qt.alpha(Theme.primary, keyMouse.containsMouse ? 0.45 : 0.3) : Qt.alpha(Theme.fg, keyMouse.containsMouse ? 0.18 : special ? 0.07 : 0.11)

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.dur(80)
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: key.modelData === "space" ? "" : key.modelData === "hide" ? "\u{F030F}" : root.shift && !key.special ? key.modelData.toUpperCase() : key.modelData
                            color: Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize + 3
                        }

                        MouseArea {
                            id: keyMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.press(key.modelData)
                        }
                    }
                }
            }
        }
    }
}
