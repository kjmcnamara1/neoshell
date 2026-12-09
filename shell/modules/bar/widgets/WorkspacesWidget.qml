pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import qs.services
import qs.theme

// This output's workspaces as pills (DMS "pills" style): the active one is a
// long accent2 capsule, occupied ones brighter than empty ones, urgent red.
// Click focuses (the wheel is the bar's: [bar] scrollWorkspaces).
// `[bar] workspaceLabels` prints indices.
BarWidget {
    id: root

    readonly property string output: bar ? bar.screen.name : ""
    readonly property var list: Compositor.outputWorkspaces(output)
    readonly property bool labels: Config.get("bar.workspaceLabels", false)
    readonly property real thick: Math.round((bar ? bar.barHeight : 40) * 0.7)
    readonly property bool focusedOutput: Compositor.focusedOutput === output

    spacing: 4

    Repeater {
        model: root.list

        Rectangle {
            id: pill

            required property var modelData
            readonly property bool active: modelData.is_active
            readonly property bool hovered: pillMouse.containsMouse

            anchors.verticalCenter: parent.verticalCenter
            height: Math.round(root.thick * (root.labels ? 0.62 : 0.5))
            width: Math.round(root.thick * (active ? 1.05 : 0.7) * (root.labels ? 1.15 : 1))
            radius: height / 2
            color: modelData.urgent ? Theme.urgent : active ? (root.focusedOutput ? Theme.accent2 : Qt.alpha(Theme.info, 0.55)) : hovered ? Qt.alpha(Theme.fg, 0.55) : modelData.occupied ? Qt.alpha(Theme.fg, 0.4) : Qt.alpha(Theme.fg, 0.18)

            Behavior on width {
                NumberAnimation {
                    duration: Theme.dur(160)
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: Theme.dur(160)
                }
            }

            Text {
                anchors.centerIn: parent
                visible: root.labels
                text: pill.modelData.name || pill.modelData.idx
                color: pill.active || pill.modelData.urgent ? Theme.bg : Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(pill.height * 0.7)
                font.bold: pill.active
            }

            MouseArea {
                id: pillMouse

                anchors.fill: parent
                anchors.margins: -2
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Compositor.focusWorkspace(pill.modelData.id)
            }
        }
    }
}
