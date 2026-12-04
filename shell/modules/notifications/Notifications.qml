pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components
import qs.services

// Popups (neoshell:notifications, top-right under the bar on the focused
// screen, no keyboard unless `nsh notifications focus`) and the history panel
// (neoshell:notification-center, right side, Exclusive keyboard while open).
// Keys: [keys.normal] + [keys.notifications] (a actions, D DND; X = wipe group).
Scope {
    id: root

    readonly property var tables: ({
            normal: Object.assign({}, Config.get("keys.normal", {}), Config.get("keys.notifications", {}))
        })
    readonly property var hintItems: [
        {
            action: "down",
            label: "next"
        },
        {
            action: "activate",
            label: "open"
        },
        {
            action: "actions",
            label: "actions"
        },
        {
            action: "dismiss",
            label: "dismiss"
        },
        {
            action: "wipe",
            label: "clear app"
        },
        {
            action: "dnd",
            label: "DND"
        },
        {
            action: "close",
            label: "close"
        },
        {
            action: "help",
            label: "keys"
        }
    ]
    readonly property int maxPopups: Config.get("notifications.maxPopups", 5)

    // ---- popups ----
    LazyLoader {
        active: Notifs.popups.length > 0 && !Notifs.historyOpen

        GlassWindow {
            id: popWin

            module: "notifications"
            glass: popPanel
            screen: Niri.focusedScreen()
            implicitWidth: Config.get("notifications.width", 380)
            implicitHeight: popPanel.height
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            anchors.top: true
            anchors.right: true
            margins.top: 8 // qmllint disable missing-property
            margins.right: 8 // qmllint disable missing-property
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: Notifs.popupFocus ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            VimNavCore {
                id: popNav

                tables: root.tables
                onCloseRequested: {
                    if (!popList.closePicker())
                        Notifs.popupFocus = false;
                }
                onAction: (name, count) => name === "help" ? popHints.expanded = !popHints.expanded : popList.act(name, count)
            }

            Component.onDestruction: Notifs.popupHovered = false

            GlassPanel {
                id: popPanel

                width: parent.width
                height: Math.min(popList.contentHeight, 900) + 20 + (popHints.visible ? popHints.height + 8 : 0)
                padding: 10

                HoverHandler {
                    onHoveredChanged: Notifs.popupHovered = hovered
                }

                Item {
                    focus: true
                    Keys.onPressed: event => popNav.handle(event)
                }

                NotificationList {
                    id: popList

                    width: parent.width
                    height: Math.min(contentHeight, 900)
                    mode: "popup"
                    keyboard: Notifs.popupFocus
                    entries: Notifs.popups.slice(0, root.maxPopups)
                    interactive: false
                }

                KeyHints {
                    id: popHints

                    anchors.top: popList.bottom
                    anchors.topMargin: 8
                    width: parent.width
                    nav: popNav
                    visible: Notifs.popupFocus
                    items: root.hintItems
                }
            }
        }
    }

    // ---- history panel ----
    LazyLoader {
        active: Notifs.historyOpen

        GlassWindow {
            id: histWin

            module: "notification-center"
            glass: histPanel
            screen: Niri.focusedScreen()
            implicitWidth: Config.get("notifications.width", 380) + 40
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            anchors.top: true
            anchors.right: true
            anchors.bottom: true
            margins.top: 8 // qmllint disable missing-property
            margins.right: 8 // qmllint disable missing-property
            margins.bottom: 8 // qmllint disable missing-property
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            VimNavCore {
                id: histNav

                tables: root.tables
                Component.onCompleted: reset()
                onCloseRequested: {
                    if (!histList.closePicker())
                        Notifs.historyOpen = false;
                }
                onAction: (name, count) => name === "help" ? histHints.expanded = !histHints.expanded : histList.act(name, count)
            }

            GlassPanel {
                id: histPanel

                anchors.fill: parent
                padding: 14

                Item {
                    focus: true
                    Keys.onPressed: event => histNav.handle(event)
                }

                Row {
                    id: titleRow

                    width: parent.width
                    spacing: 10

                    Text {
                        text: "Notifications"
                        color: Theme.fg
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize + 1
                        font.bold: true
                    }

                    Text {
                        anchors.baseline: parent.children[0].baseline
                        text: Notifs.history.length + (Notifs.dnd ? "  ·  do not disturb" : "") + (Notifs.enabled ? "" : "  ·  daemon off")
                        color: Notifs.dnd ? Theme.warn : Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 2
                    }
                }

                NotificationList {
                    id: histList

                    anchors.top: titleRow.bottom
                    anchors.topMargin: 10
                    anchors.bottom: histHints.top
                    anchors.bottomMargin: 10
                    width: parent.width
                    mode: "history"
                    keyboard: true
                    entries: Notifs.history
                }

                Text {
                    anchors.centerIn: parent
                    visible: Notifs.history.length === 0
                    text: "No notifications"
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                }

                KeyHints {
                    id: histHints

                    anchors.bottom: parent.bottom
                    width: parent.width
                    nav: histNav
                    items: root.hintItems
                }
            }
        }
    }
}
