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
// Keys: [keys.normal] + [keys.notifications] (a actions, D DND; X = wipe group;
// R in the history panel sets a reminder: "10m tea", "14:30 call").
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
            action: "reminder",
            label: "remind me"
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
    GlassLoader {
        open: Notifs.popups.length > 0 && !Notifs.historyOpen

        GlassWindow {
            id: popWin

            module: "notifications"
            glass: popPanel
            shadow: Theme.shadow
            screen: Compositor.focusedScreen()
            implicitWidth: Theme.s(Config.get("notifications.width", 380)) + 2 * inset
            implicitHeight: popPanel.height + 2 * inset
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            anchors.top: true
            anchors.right: true
            margins.top: 8 - inset // qmllint disable missing-property
            margins.right: 8 - inset // qmllint disable missing-property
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

                x: popWin.inset
                y: popWin.inset
                width: parent.width - 2 * popWin.inset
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
    GlassLoader {
        open: Notifs.historyOpen

        GlassWindow {
            id: histWin

            module: "notification-center"
            glass: histPanel
            shadow: Theme.shadow
            screen: Compositor.focusedScreen()
            implicitWidth: Theme.s(Config.get("notifications.width", 380) + 40) + 2 * inset
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            anchors.top: true
            anchors.right: true
            anchors.bottom: true
            margins.top: 8 - inset // qmllint disable missing-property
            margins.right: 8 - inset // qmllint disable missing-property
            margins.bottom: 8 - inset // qmllint disable missing-property
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            property bool reminding: false
            property string reminderError: ""

            function submitReminder(): void {
                const err = Reminders.add(reminderField.text);
                reminderError = err;
                if (err === "") {
                    reminding = false;
                    histNav.mode = "normal";
                }
            }

            VimNavCore {
                id: histNav

                tables: Object.assign({}, root.tables, {
                    insert: Config.get("keys.insert", {})
                })
                hasInput: histWin.reminding
                Component.onCompleted: reset()
                onModeChanged: {
                    if (mode === "normal")
                        histWin.reminding = false;
                }
                onCloseRequested: {
                    if (!histList.closePicker())
                        Notifs.historyOpen = false;
                }
                onAction: (name, count) => {
                    if (histWin.reminding && name === "activate")
                        histWin.submitReminder();
                    else if (name === "reminder") {
                        histWin.reminding = true;
                        histWin.reminderError = "";
                        reminderField.text = "";
                        histNav.mode = "insert";
                        reminderField.forceActiveFocus();
                    } else if (name === "help")
                        histHints.expanded = !histHints.expanded;
                    else
                        histList.act(name, count);
                }
            }

            GlassPanel {
                id: histPanel

                anchors.fill: parent
                anchors.margins: histWin.inset
                padding: 14

                Item {
                    focus: histNav.mode === "normal"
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

                Column {
                    id: reminderBox

                    anchors.top: titleRow.bottom
                    anchors.topMargin: visible ? 10 : 0
                    width: parent.width
                    spacing: 6
                    visible: histWin.reminding || Reminders.list.length > 0
                    height: visible ? implicitHeight : 0

                    Rectangle {
                        visible: histWin.reminding
                        width: parent.width
                        height: 34
                        radius: height / 2
                        color: Qt.alpha(Theme.bg, 0.45)
                        border.width: 1
                        border.color: histWin.reminderError !== "" ? Theme.urgent : Theme.primary

                        VimTextField {
                            id: reminderField

                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            verticalAlignment: TextInput.AlignVCenter
                            nav: histNav
                            color: Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: reminderField.text === ""
                                text: "10m tea  ·  1h30m stretch  ·  14:30 call  ·  7pm dinner"
                                color: Theme.muted
                                font: reminderField.font
                            }
                        }
                    }

                    Text {
                        visible: histWin.reminderError !== ""
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: histWin.reminderError
                        color: Theme.urgent
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 2
                    }

                    Repeater {
                        model: Reminders.list

                        Text {
                            required property var modelData

                            width: reminderBox.width
                            elide: Text.ElideRight
                            text: "\u{F0020}  " + Qt.formatDateTime(new Date(modelData.at), new Date(modelData.at).toDateString() === new Date().toDateString() ? "HH:mm" : "ddd HH:mm") + "  " + modelData.text
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 1
                        }
                    }
                }

                NotificationList {
                    id: histList

                    anchors.top: reminderBox.bottom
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
