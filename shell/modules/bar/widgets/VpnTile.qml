import QtQuick
import qs.theme

// A square-ish button of the VPN popup: a glyph (or flag) and, for pins, a
// short label. `selected` is the keyboard selection, `active` the connected one.
Rectangle {
    id: root

    property string glyph: ""
    property string label: ""
    property bool selected: false
    property bool active: false
    property bool pinned: false

    signal clicked

    implicitHeight: Theme.s(36)
    radius: Theme.radius - 4
    color: Qt.alpha(root.active ? Theme.primary : Theme.overlay, root.active ? 0.25 : mouse.containsMouse ? 0.4 : 0.25)
    border.width: 1
    border.color: selected ? Theme.primary : Qt.alpha(Theme.fg, Theme.glassBorder)

    Row {
        anchors.centerIn: parent
        spacing: Theme.s(6)
        width: Math.min(implicitWidth, parent.width - Theme.s(12))

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.glyph
            color: root.active ? Theme.primary : Theme.fg
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize + (root.label === "" ? 6 : 2)
        }

        PopupText {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.label !== ""
            width: Math.min(implicitWidth, root.width - Theme.s(48))
            text: root.label
            color: root.active ? Theme.primary : Theme.fg
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
