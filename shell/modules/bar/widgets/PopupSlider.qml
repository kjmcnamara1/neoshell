import QtQuick
import qs.theme

// A 0–1 slider line in a bar popup; h/l adjust it through the popup's adjust().
// `level` (0–1, < 0 = none) draws a live meter over the fill, scaled to the
// set value so it never passes it (volume bars).
Item {
    id: root

    property string glyph: ""
    property real value: 0
    property string detail: Math.round(value * 100) + "%"
    property bool selected: false
    property bool dim: false
    property real level: -1
    property color levelColor: Theme.info

    signal moved(real value)
    signal clicked

    property real bleed: Theme.popupPadding

    width: parent ? parent.width : 300
    height: Theme.s(34)

    Rectangle {
        x: -root.bleed
        width: root.width + 2 * root.bleed
        height: parent.height
        radius: root.bleed > 0 ? 0 : 6
        color: Qt.alpha(Theme.primary, root.selected || hoverZone.hovered ? 0.2 : 0)
    }

    HoverHandler {
        id: hoverZone
    }

    Text {
        id: icon

        anchors.left: parent.left
        anchors.leftMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 24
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
        height: root.level >= 0 ? 10 : 6
        radius: height / 2
        color: Qt.alpha(Theme.fg, 0.15)

        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, root.value))
            height: parent.height
            radius: parent.radius
            color: root.dim ? Theme.muted : root.level >= 0 ? Qt.alpha(Theme.fg, 0.55) : Theme.primary
        }

        Rectangle {
            visible: root.level >= 0 && !root.dim
            width: parent.width * Math.max(0, Math.min(1, root.value)) * Math.max(0, Math.min(1, root.level))
            height: parent.height
            radius: parent.radius
            color: root.levelColor

            Behavior on width {
                NumberAnimation {
                    duration: 60
                }
            }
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
