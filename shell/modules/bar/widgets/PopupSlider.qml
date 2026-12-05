import QtQuick
import qs.theme

// A 0–1 slider line in a bar popup; h/l adjust it through the popup's adjust().
Rectangle {
    id: root

    property string glyph: ""
    property real value: 0
    property string detail: Math.round(value * 100) + "%"
    property bool selected: false
    property bool dim: false

    signal moved(real value)
    signal clicked

    width: parent ? parent.width : 300
    height: 34
    radius: 6
    color: selected ? Qt.alpha(Theme.accent, 0.18) : "transparent"
    border.width: selected ? 1 : 0
    border.color: Theme.accent

    Text {
        id: icon

        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: 22
        text: root.glyph
        color: root.dim ? Theme.muted : Theme.fg
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize + 3

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }
    }

    Rectangle {
        id: track

        anchors.left: icon.right
        anchors.leftMargin: 6
        anchors.right: detailText.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        height: 6
        radius: 3
        color: Qt.alpha(Theme.fg, 0.15)

        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, root.value))
            height: parent.height
            radius: parent.radius
            color: root.dim ? Theme.muted : Theme.accent
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            anchors.margins: -8
            onPressed: mouse => root.moved(Math.max(0, Math.min(1, (mouse.x - 8) / track.width)))
            onPositionChanged: mouse => root.moved(Math.max(0, Math.min(1, (mouse.x - 8) / track.width)))
        }
    }

    Text {
        id: detailText

        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(48, implicitWidth)
        horizontalAlignment: Text.AlignRight
        text: root.detail
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 1
    }
}
