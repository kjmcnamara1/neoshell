pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.theme

// This output's open windows as app icons, left to right (workspaces in
// order, then columns); neighbouring windows of one app collapse to one icon
// with "×N". Windows off the active workspace are dimmed, the focused app is
// underlined (red when urgent). Click focuses the app's window, clicking
// again cycles through its windows.
BarWidget {
    id: root

    readonly property string output: bar ? bar.screen.name : ""
    readonly property var apps: Compositor.outputApps(output)

    function icon(appId: string): string {
        const e = DesktopEntries.heuristicLookup(appId);
        return Quickshell.iconPath(e ? e.icon : appId, true) || Quickshell.iconPath("application-x-executable", true);
    }

    shown: apps.length > 0
    spacing: 8

    Repeater {
        model: root.apps

        Item {
            id: app

            required property var modelData

            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            implicitWidth: appRow.implicitWidth
            implicitHeight: root.implicitHeight
            opacity: modelData.active ? 1 : 0.45

            Row {
                id: appRow

                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                IconImage {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 18
                    source: root.icon(app.modelData.app_id)
                }

                BarText {
                    visible: app.modelData.count > 1
                    text: "×" + app.modelData.count
                    color: Theme.muted
                    font.pixelSize: Theme.fontSize - 2
                }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 5
                visible: app.modelData.focused || app.modelData.urgent
                width: 12
                height: 2
                radius: 1
                color: app.modelData.urgent ? Theme.urgent : Theme.accent
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const ids = app.modelData.ids;
                    const f = Compositor.focusedWindow;
                    const i = f ? ids.indexOf(f.id) : -1;
                    Compositor.focusWindow(ids[(i + 1) % ids.length]);
                }
            }
        }
    }
}
