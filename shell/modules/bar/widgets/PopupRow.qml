import QtQuick
import qs.theme

// One selectable line in a bar popup: glyph · label · detail, then a toggle
// switch (`toggle` 0/1; -1 = none) or a chevron (`chevron`: opens more).
// Selection and hover shade the whole width of the popup (flat inner edges,
// the panel's own rounding outside); `bleed` is how far that reaches past the
// row (the panel padding; 0 inside cards). `indent` shifts the content only.
Item {
    id: root

    property string glyph: ""
    property string label: ""
    property string detail: ""
    property bool selected: false
    property bool dim: false
    property bool active: false // e.g. the connected network, the default sink
    property bool chevron: false
    property int toggle: -1
    property real bleed: Theme.popupPadding
    property real indent: 0
    readonly property bool hot: selected || mouse.containsMouse

    signal clicked

    width: parent ? parent.width : 300
    height: Theme.s(32)

    Rectangle {
        x: -root.bleed
        width: root.width + 2 * root.bleed
        height: parent.height
        radius: root.bleed > 0 ? 0 : 6
        color: Qt.alpha(Theme.primary, root.hot ? 0.2 : 0)

        Behavior on color {
            ColorAnimation {
                duration: Theme.dur(90)
            }
        }
    }

    Text {
        id: icon

        anchors.left: parent.left
        anchors.leftMargin: 4 + root.indent
        anchors.verticalCenter: parent.verticalCenter
        width: 24
        text: root.glyph
        color: root.active ? Theme.primary : root.dim ? Theme.muted : Theme.fg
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
        color: root.active ? Theme.primary : root.dim ? Theme.muted : Theme.fg
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize
    }

    Text {
        id: detailText

        anchors.right: trail.left
        anchors.rightMargin: trail.width > 0 ? 10 : 0
        anchors.verticalCenter: parent.verticalCenter
        text: root.detail
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 1
    }

    Item {
        id: trail

        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        width: root.toggle >= 0 ? sw.width : root.chevron ? chev.width : 0
        height: parent.height

        ToggleSwitch {
            id: sw

            anchors.verticalCenter: parent.verticalCenter
            visible: root.toggle >= 0
            on: root.toggle === 1
        }

        Text {
            id: chev

            anchors.verticalCenter: parent.verticalCenter
            visible: root.chevron && root.toggle < 0
            text: "\u{F0142}" // chevron-right
            color: Qt.alpha(Theme.muted, 0.8)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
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
