import QtQuick
import qs.theme

// Horizontal fill bar, 0..1.
Rectangle {
    property real value: 0
    property color fill: Theme.primary

    height: 6
    radius: 3
    color: Qt.alpha(Theme.fg, 0.12)

    Rectangle {
        width: parent.width * Math.max(0, Math.min(1, parent.value))
        height: parent.height
        radius: parent.radius
        color: parent.fill
    }
}
