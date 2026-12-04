import QtQuick
import qs.theme

// Rounded sub-panel inside the dashboard glass; accent ring when selected.
Rectangle {
    id: root

    property bool selected: false
    property real padding: 14
    default property alias content: body.data

    radius: Theme.radius - 4
    color: Qt.alpha(Theme.overlay, root.selected ? 0.45 : 0.25)
    border.width: root.selected ? 2 : 1
    border.color: root.selected ? Theme.accent : Qt.alpha(Theme.fg, Theme.glassBorder)

    Item {
        id: body

        anchors.fill: parent
        anchors.margins: root.padding
    }
}
