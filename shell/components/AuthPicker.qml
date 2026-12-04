import QtQuick
import qs.theme

// One "‹ value ›" row inside AuthCard (greeter user/session, polkit identity).
// h/l cycle it while `selected`; the surface owns the index.
Rectangle {
    id: root

    property string label: ""
    property string value: ""
    property bool selected: false
    // Arrows only when there is something to cycle to.
    property bool cycles: true

    width: parent ? parent.width : 300
    height: 34
    radius: 10
    color: selected ? Qt.alpha(Theme.accent, 0.18) : Qt.alpha(Theme.bg, 0.25)
    border.width: selected ? 2 : 1
    border.color: selected ? Theme.accent : Qt.alpha(Theme.fg, 0.08)

    Text {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 2
    }

    Text {
        anchors.centerIn: parent
        width: parent.width - 150
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: root.cycles && root.selected ? "‹  " + root.value + "  ›" : root.value
        color: root.selected ? Theme.fg : Qt.alpha(Theme.fg, 0.85)
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
        font.bold: root.selected
    }
}
