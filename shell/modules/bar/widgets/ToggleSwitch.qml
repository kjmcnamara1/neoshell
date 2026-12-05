import QtQuick
import qs.theme

// Pill switch for on/off rows: outline track + outline knob when off, accent
// track with the knob right when on.
Item {
    id: root

    property bool on: false

    implicitWidth: 30
    implicitHeight: 16

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.on ? Theme.accent : "transparent"
        border.width: root.on ? 0 : 1.5
        border.color: Theme.muted

        Behavior on color {
            ColorAnimation {
                duration: Theme.dur(140)
            }
        }
    }

    Rectangle {
        y: 3
        width: parent.height - 6
        height: width
        radius: width / 2
        x: root.on ? parent.width - width - 3 : 3
        color: root.on ? Theme.bg : "transparent"
        border.width: root.on ? 0 : 1.5
        border.color: Theme.muted

        Behavior on x {
            NumberAnimation {
                duration: Theme.dur(140)
                easing.type: Easing.OutCubic
            }
        }
    }
}
