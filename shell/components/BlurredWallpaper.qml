import QtQuick
import QtQuick.Effects

// Full-surface blurred image. Used where the compositor cannot blur for us:
// lockscreen and greeter (session-lock surfaces get no niri background effects)
// and the overview backdrop.
Item {
    id: root

    property string source: ""
    property real blur: 1.0
    property int blurMax: 64
    property color dim: Qt.rgba(0, 0, 0, 0.25)

    Image {
        id: img

        anchors.fill: parent
        source: root.source === "" ? "" : (root.source.startsWith("/") ? "file://" + root.source : root.source)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        visible: false
        sourceSize.width: root.width
        sourceSize.height: root.height
    }

    MultiEffect {
        anchors.fill: parent
        source: img
        blurEnabled: true
        blur: root.blur
        blurMax: root.blurMax
        autoPaddingEnabled: false
    }

    Rectangle {
        anchors.fill: parent
        color: root.dim
    }
}
