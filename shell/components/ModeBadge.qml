import QtQuick
import qs.theme

// INSERT / NORMAL pill for surfaces with a text field.
Rectangle {
    id: root

    required property VimNavCore nav
    readonly property bool insert: nav.mode === "insert"

    visible: nav.hasInput
    implicitWidth: label.implicitWidth + 14
    implicitHeight: label.implicitHeight + 6
    radius: height / 2
    color: Qt.alpha(insert ? Theme.primary : Theme.muted, 0.25)
    border.width: 1
    border.color: insert ? Theme.primary : Theme.muted

    Text {
        id: label

        anchors.centerIn: parent
        text: root.insert ? "INSERT" : "NORMAL"
        color: root.insert ? Theme.primary : Theme.fg
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 3
        font.bold: true
    }
}
