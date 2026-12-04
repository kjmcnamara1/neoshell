import QtQuick
import qs.theme

// The only way a surface gets a background: theme tint + hairline border + top
// highlight. The blur itself comes from the window (GlassWindow) or, on lock and
// greeter, from a BlurredWallpaper drawn underneath.
Item {
    id: root

    property real radius: Theme.radius
    property color tint: Theme.surface
    property real tintAlpha: Theme.glassAlpha
    property real padding: 0
    default property alias content: body.data

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Qt.alpha(root.tint, root.tintAlpha)
        border.width: 1
        border.color: Qt.alpha(Theme.fg, Theme.glassBorder)
    }

    Rectangle {
        anchors.top: parent.top
        anchors.topMargin: 1
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.radius
        anchors.rightMargin: root.radius
        height: 1
        color: Qt.alpha(Theme.fg, Theme.glassHighlight)
    }

    Item {
        id: body

        anchors.fill: parent
        anchors.margins: root.padding
    }
}
