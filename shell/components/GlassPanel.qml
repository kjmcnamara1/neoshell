pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import qs.theme

// The only way a surface gets a background: theme tint + hairline border + top
// highlight. The blur itself comes from the window (GlassWindow) or, on lock and
// greeter, from a BlurredWallpaper drawn underneath. `shadow` (px) draws a drop
// shadow outside the panel only (masked, so the glass is not darkened); the
// window must leave that much room (GlassWindow.shadow does).
Item {
    id: root

    property real radius: Theme.radius
    property color tint: Theme.bg
    property real tintAlpha: Theme.glassAlpha
    property real padding: 0
    property real shadow: 0
    // Borderless (the bar): no hairline border and no top highlight.
    property bool flush: false
    default property alias content: body.data

    Item {
        id: shadowBox

        visible: root.shadow > 0
        x: -root.shadow
        y: -root.shadow
        width: root.width + 2 * root.shadow
        height: root.height + 2 * root.shadow
        layer.enabled: visible
        layer.effect: MultiEffect {
            maskEnabled: true
            maskInverted: true
            maskSource: shadowMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }

        RectangularShadow {
            x: root.shadow
            y: root.shadow + root.shadow / 6
            width: root.width
            height: root.height
            radius: root.radius
            blur: root.shadow
            color: Qt.alpha("black", Theme.shadowAlpha)
        }
    }

    Item {
        id: shadowMask

        visible: false
        layer.enabled: root.shadow > 0
        x: shadowBox.x
        y: shadowBox.y
        width: shadowBox.width
        height: shadowBox.height

        Rectangle {
            x: root.shadow
            y: root.shadow
            width: root.width
            height: root.height
            radius: root.radius
            color: "black"
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Qt.alpha(root.tint, root.tintAlpha)
        border.width: root.flush ? 0 : 1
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
        visible: !root.flush
        color: Qt.alpha(Theme.fg, Theme.glassHighlight)
    }

    Item {
        id: body

        anchors.fill: parent
        anchors.margins: root.padding
    }
}
