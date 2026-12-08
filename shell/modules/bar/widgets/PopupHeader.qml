import QtQuick
import qs.theme

// Popup header: a large glyph top-left with the title stacked over a status
// line, then on the right a text (`rightText`), action buttons (`actions`) and
// a big toggle (`toggle` 0/1; -1 = none). Children go below as details, then a
// rule. `backdrop` content (a graph) is drawn behind the whole header.
// `selected` marks the toggle as the keyboard-selected item.
Item {
    id: root

    property string glyph: ""
    property color glyphColor: Theme.fg
    property string title: ""
    property string status: ""
    property color statusColor: Theme.muted
    property real statusOpacity: 1
    property string rightText: ""
    property color rightColor: Theme.fg
    property real rightSize: 4 // relative to Theme.fontSize
    property int toggle: -1
    property bool selected: false
    property bool rule: true
    default property alias details: detailBox.data
    property alias actions: actionRow.data
    property alias backdrop: back.data
    property alias icon: iconBox.data // an Item drawn instead of `glyph`

    signal toggled

    width: parent ? parent.width : 300
    implicitHeight: col.implicitHeight

    Item {
        id: back

        anchors.fill: parent
        anchors.bottomMargin: root.rule ? 8 : 0
        clip: true
    }

    Column {
        id: col

        width: parent.width
        spacing: Theme.s(8)

        Item {
            width: parent.width
            height: Theme.s(52)

            Item {
                id: icon

                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.s(48)
                height: parent.height

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.glyph
                    color: root.glyphColor
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize + 24
                }

                Item {
                    id: iconBox

                    anchors.verticalCenter: parent.verticalCenter
                    width: childrenRect.width
                    height: childrenRect.height
                }
            }

            Column {
                anchors.left: icon.right
                anchors.right: trailing.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                PopupText {
                    width: parent.width
                    text: root.title
                    size: 3
                    font.bold: true
                }

                PopupText {
                    width: parent.width
                    visible: text !== ""
                    text: root.status
                    opacity: root.statusOpacity
                    color: root.statusColor
                    size: -1
                }
            }

            Row {
                id: trailing

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.s(8)

                Row {
                    id: actionRow

                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.s(2)
                }

                PopupText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: text !== ""
                    text: root.rightText
                    color: root.rightColor
                    size: root.rightSize
                    font.bold: true
                }

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.toggle >= 0
                    width: visible ? sw.width + 8 : 0
                    height: sw.height + 8

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Qt.alpha(Theme.primary, root.selected || swMouse.containsMouse ? 0.2 : 0)
                    }

                    ToggleSwitch {
                        id: sw

                        anchors.centerIn: parent
                        implicitWidth: Theme.s(46)
                        implicitHeight: Theme.s(24)
                        width: implicitWidth
                        height: implicitHeight
                        on: root.toggle === 1
                    }

                    MouseArea {
                        id: swMouse

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true
                        onClicked: root.toggled()
                    }
                }
            }
        }

        Column {
            id: detailBox

            width: parent.width
            spacing: Theme.s(4)
            visible: children.length > 0
        }

        PopupRule {
            visible: root.rule
        }
    }
}
