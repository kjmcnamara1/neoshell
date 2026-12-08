import QtQuick
import qs.theme

// "Label  value" with the label muted. Extra children go after the value.
// `alignRight` hugs the right edge.
Item {
    id: root

    property string label: ""
    property string value: ""
    property bool alignRight: false
    default property alias extra: tail.data

    implicitHeight: row.implicitHeight

    Row {
        id: row

        anchors.left: root.alignRight ? undefined : parent.left
        anchors.right: root.alignRight ? parent.right : undefined
        spacing: Theme.s(8)

        PopupText {
            text: root.label
            color: Theme.muted
        }

        PopupText {
            visible: root.value !== ""
            text: root.value
        }

        Row {
            id: tail

            spacing: Theme.s(8)
        }
    }
}
