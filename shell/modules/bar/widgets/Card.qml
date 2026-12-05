import QtQuick
import qs.theme

// Rounded sub-panel inside popup glass; shaded when selected.
Rectangle {
    id: root

    property bool selected: false
    property real padding: 14
    default property alias content: body.data

    radius: Theme.radius - 4
    color: root.selected ? Qt.alpha(Theme.fg, 0.1) : Qt.alpha(Theme.overlay, 0.25)
    border.width: 1
    border.color: Qt.alpha(Theme.fg, Theme.glassBorder)

    Item {
        id: body

        anchors.fill: parent
        anchors.margins: root.padding
    }
}
