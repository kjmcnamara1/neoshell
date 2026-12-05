import QtQuick
import qs.theme

// One selectable line in a bar popup: glyph · label · detail.
Rectangle {
    id: root

    property string glyph: ""
    property string label: ""
    property string detail: ""
    property bool selected: false
    property bool dim: false
    property bool active: false // e.g. the connected network, the default sink

    signal clicked

    width: parent ? parent.width : 300
    height: 30
    radius: 6
    color: selected ? Qt.alpha(Theme.accent, 0.18) : mouse.containsMouse ? Qt.alpha(Theme.fg, 0.06) : "transparent"
    border.width: selected ? 1 : 0
    border.color: Theme.accent

    Text {
        id: icon

        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: 22
        text: root.glyph
        color: root.active ? Theme.accent : root.dim ? Theme.muted : Theme.fg
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize + 3
    }

    Text {
        anchors.left: icon.right
        anchors.leftMargin: 6
        anchors.right: detailText.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        elide: Text.ElideRight
        color: root.active ? Theme.accent : root.dim ? Theme.muted : Theme.fg
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
    }

    Text {
        id: detailText

        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: root.detail
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 1
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onClicked: root.clicked()
    }
}
