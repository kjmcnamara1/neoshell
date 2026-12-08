import QtQuick
import qs.theme

// Small icon button for the right side of a PopupHeader.
Item {
    id: root

    property string glyph: ""
    property bool active: false
    property bool busy: false
    property bool selected: false

    signal clicked

    width: Theme.s(30)
    height: Theme.s(30)

    Rectangle {
        anchors.fill: parent
        radius: Theme.s(8)
        color: Qt.alpha(root.active ? Theme.primary : Theme.fg, root.active ? 0.2 : root.selected || mouse.containsMouse ? 0.12 : 0)
        border.width: root.selected ? 1 : 0
        border.color: Theme.primary

        Behavior on color {
            ColorAnimation {
                duration: Theme.dur(90)
            }
        }
    }

    Text {
        anchors.centerIn: parent
        text: root.glyph
        color: root.active ? Theme.primary : mouse.containsMouse ? Theme.fg : Theme.muted
        opacity: root.busy ? 0.5 : 1
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize + 5
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
