pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.theme

// StatusNotifier items folded behind a chevron; hovering the widget slides
// them open, and they fold 0.8 s after the pointer leaves (or when the menu
// closes). Item click activates (or opens the menu of menu-only items), right
// click opens its menu; right click on the chevron lists every item.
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
    clickPopup: false
    onRightClicked: openMenu(null)
    onOpenChanged: if (!open && !hov.hovered)
        foldTimer.restart()

    popup: Component {
        TrayPopup {}
    }

    HoverHandler {
        id: hov

        onHoveredChanged: {
            if (hovered) {
                foldTimer.stop();
                root.expanded = true;
            } else if (!root.open) {
                foldTimer.restart();
            }
        }
    }

    Timer {
        id: foldTimer

        interval: 800
        onTriggered: root.expanded = false
    }

    Item {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        height: icons.implicitHeight
        width: root.expanded ? icons.implicitWidth : 0
        clip: true

        Behavior on width {
            NumberAnimation {
                duration: Theme.dur(220)
                easing.type: Easing.OutCubic
            }
        }

        Row {
            id: icons

            anchors.right: parent.right
            spacing: 8

            Repeater {
                model: SystemTray.items

                IconImage {
                    id: icon

                    required property SystemTrayItem modelData

                    implicitSize: 18
                    source: modelData.icon

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton || icon.modelData.onlyMenu)
                                root.openMenu(icon.modelData);
                            else
                                icon.modelData.activate();
                        }
                    }
                }
            }
        }
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(0xF0141) // chevron-left
        rotation: root.expanded ? 180 : 0
        color: Theme.muted

        Behavior on rotation {
            NumberAnimation {
                duration: Theme.dur(220)
            }
        }
    }
}
