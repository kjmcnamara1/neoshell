pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.theme

// StatusNotifier items behind a chevron: click (or hover) expands, and the
// icons fold away 2 s after the pointer leaves. Item click activates (or opens
// the menu of menu-only items), right click opens its menu; chevron right click
// lists every item with keyboard navigation.
BarWidget {
    id: root

    // Item whose menu the next popup opens directly (right click); null lists items.
    property var menuItem: null
    property bool expanded: false

    function openMenu(item: var): void {
        menuItem = item;
        if (!open)
            togglePopup();
    }

    shown: SystemTray.items.values.length > 0 // qmllint disable missing-property
    spacing: 8
    onTriggered: expanded = !expanded
    onRightClicked: openMenu(null)
    onHoveredChanged: hovered || open ? foldTimer.stop() : foldTimer.restart()

    clickPopup: false

    popup: Component {
        TrayPopup {}
    }

    Timer {
        id: foldTimer

        interval: 2000
        onTriggered: root.expanded = false
    }

    Repeater {
        model: root.expanded ? SystemTray.items : null

        IconImage {
            id: icon

            required property SystemTrayItem modelData

            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
            implicitSize: 18
            source: modelData.icon

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onEntered: foldTimer.stop()
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton || icon.modelData.onlyMenu)
                        root.openMenu(icon.modelData);
                    else
                        icon.modelData.activate();
                }
            }
        }
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(root.expanded ? 0xF0142 : 0xF0141) // chevron right / left
        color: Theme.muted
    }
}
