pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components

// M0 demo surface: proves glass, theme live-reload and the vim key model.
// nsh demo toggle|open|close
Scope {
    id: root

    property bool open: false
    property string activated: ""
    readonly property var source: Array.from({
        length: 30
    }, (_, i) => "Item " + (i + 1) + " — " + ["alpha", "bravo", "charlie", "delta", "echo"][i % 5])

    IpcHandler {
        target: "demo"

        function toggle(): void {
            root.open = !root.open;
        }

        function open(): void {
            root.open = true;
        }

        function close(): void {
            root.open = false;
        }
    }

    LazyLoader {
        active: root.open

        GlassWindow {
            id: win

            module: "demo"
            glass: panel
            implicitWidth: 560
            implicitHeight: 440
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            VimNav {
                id: vimNav

                hasInput: true
                Component.onCompleted: reset()
                onCloseRequested: root.open = false
                onAction: (name, count) => {
                    const n = list.count;
                    if (name === "down")
                        list.currentIndex = Math.min(n - 1, list.currentIndex + count);
                    else if (name === "up")
                        list.currentIndex = Math.max(0, list.currentIndex - count);
                    else if (name === "first")
                        list.currentIndex = 0;
                    else if (name === "last")
                        list.currentIndex = n - 1;
                    else if (name === "half_down")
                        list.currentIndex = Math.min(n - 1, list.currentIndex + 8 * count);
                    else if (name === "half_up")
                        list.currentIndex = Math.max(0, list.currentIndex - 8 * count);
                    else if (name === "activate" && list.currentItem)
                        root.activated = list.model[list.currentIndex];
                    else if (name === "yank" && list.currentItem)
                        Quickshell.clipboardText = list.model[list.currentIndex];
                    else if (name === "help")
                        hints.expanded = !hints.expanded;
                }
            }

            GlassPanel {
                id: panel

                anchors.fill: parent
                padding: 18

                Item {
                    id: normalSink

                    focus: vimNav.mode === "normal"
                    Keys.onPressed: event => vimNav.handle(event)
                }

                Column {
                    anchors.fill: parent
                    spacing: 12

                    Rectangle {
                        visible: Config.error !== ""
                        width: parent.width
                        height: visible ? errText.implicitHeight + 12 : 0
                        radius: 8
                        color: Qt.alpha(Theme.urgent, 0.25)
                        border.color: Theme.urgent

                        Text {
                            id: errText

                            anchors.fill: parent
                            anchors.margins: 6
                            text: "config error (previous config kept): " + Config.error
                            wrapMode: Text.Wrap
                            color: Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 2
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 10

                        Rectangle {
                            width: parent.width - badge.width - 10
                            height: 34
                            radius: 8
                            color: Qt.alpha(Theme.bg, 0.4)
                            border.color: field.activeFocus ? Theme.accent : Qt.alpha(Theme.fg, 0.1)

                            TextInput {
                                id: field

                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                focus: vimNav.mode === "insert"
                                color: Theme.fg
                                selectionColor: Theme.accent
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                                Keys.onPressed: event => vimNav.handle(event)
                                onTextChanged: list.currentIndex = 0
                            }

                            Text {
                                anchors.fill: field
                                verticalAlignment: Text.AlignVCenter
                                visible: field.text === ""
                                text: "search…"
                                color: Theme.muted
                                font: field.font
                            }
                        }

                        ModeBadge {
                            id: badge

                            nav: vimNav
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    ListView {
                        id: list

                        width: parent.width
                        height: parent.height - y - hints.height - status.height - 24
                        clip: true
                        model: root.source.filter(s => s.toLowerCase().includes(field.text.toLowerCase()))
                        highlightMoveDuration: Theme.dur(120)
                        highlight: Rectangle {
                            radius: 8
                            color: Qt.alpha(Theme.accent, 0.22)
                        }

                        delegate: Text {
                            required property string modelData
                            required property int index

                            width: ListView.view.width
                            height: 30
                            leftPadding: 10
                            verticalAlignment: Text.AlignVCenter
                            text: modelData
                            color: ListView.isCurrentItem ? Theme.fg : Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }
                    }

                    Text {
                        id: status

                        text: root.activated === "" ? "theme: " + Theme.name : "activated: " + root.activated
                        color: Theme.accent2
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 1
                    }

                    KeyHints {
                        id: hints

                        property bool expanded: false

                        nav: vimNav
                        width: parent.width
                        items: expanded ? Object.keys(vimNav.tables[vimNav.mode] || {}).map(a => ({
                                    action: a,
                                    label: a
                                })) : [
                            {
                                action: "down",
                                label: "down"
                            },
                            {
                                action: "up",
                                label: "up"
                            },
                            {
                                action: "activate",
                                label: "open"
                            },
                            {
                                action: "normal",
                                label: "normal"
                            },
                            {
                                action: "insert",
                                label: "search"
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
                    }
                }
            }
        }
    }
}
