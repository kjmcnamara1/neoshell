pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// This output's niri workspaces: focused / active / occupied / urgent.
// Click focuses, wheel switches, Enter opens a list.
BarWidget {
    id: root

    readonly property string output: bar ? bar.screen.name : ""
    readonly property var list: Niri.outputWorkspaces(output)

    spacing: 4
    onScrolled: steps => Niri.actOn(output, [steps > 0 ? "focus-workspace-up" : "focus-workspace-down"])

    popup: Component {
        WorkspacesPopup {
            widget: root
        }
    }

    Repeater {
        model: root.list

        Rectangle {
            id: pill

            required property var modelData

            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(22, label.implicitWidth + 12)
            height: 20
            radius: 10
            color: modelData.is_focused ? Theme.accent : modelData.is_active ? Qt.alpha(Theme.fg, 0.18) : "transparent"

            Text {
                id: label

                anchors.centerIn: parent
                text: pill.modelData.name || pill.modelData.idx
                color: pill.modelData.urgent ? Theme.urgent : pill.modelData.is_focused ? Theme.bg : pill.modelData.occupied || pill.modelData.is_active ? Theme.fg : Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: pill.modelData.is_focused || pill.modelData.urgent
            }

            MouseArea {
                anchors.fill: parent
                onClicked: Niri.focusWorkspace(root.output, pill.modelData.idx)
            }
        }
    }
}
