pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.services
import qs.components
import "pkginfo.js" as P

// Details of one pending update: `yay -Sii` for repo/AUR packages, `mise tool`
// for mise tools. Opened by Enter in the updates bar popup or
// `nsh updates info <source> <name>`. NORMAL-only VimNav: [keys.normal] plus
// [keys.windowinfo] (yank_all).
Scope {
    id: root

    readonly property var req: Updates.infoFor
    property var rows: []
    property string error: ""

    onReqChanged: {
        rows = [];
        error = "";
        if (!req)
            return;
        infoProc.running = false;
        infoProc.command = P.command(req.source, req.name);
        infoProc.running = true;
    }

    Process {
        id: infoProc

        workingDirectory: Paths.env("HOME", "/") // mise: global tools
        Component.onCompleted: environment = {
            LC_ALL: "C"
        }
        stdout: StdioCollector {
            onStreamFinished: root.rows = P.parse(text)
        }
        stderr: StdioCollector {
            onStreamFinished: root.error = text.trim()
        }
    }

    GlassLoader {
        open: root.req !== null

        GlassWindow {
            id: popup

            module: "pkginfo"
            glass: panel
            shadow: Theme.shadow
            screen: Compositor.focusedScreen()
            implicitWidth: 760 + 2 * inset
            implicitHeight: 600 + 2 * inset
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            VimNavCore {
                id: vimNav

                tables: ({
                        normal: Object.assign({}, Config.get("keys.normal", {}), Config.get("keys.windowinfo", {}))
                    })
                Component.onCompleted: reset()
                onCloseRequested: Updates.infoFor = null
                onAction: (name, count) => {
                    const n = list.count;
                    const cur = list.currentIndex;
                    if (name === "down")
                        list.currentIndex = Math.min(n - 1, cur + count);
                    else if (name === "up")
                        list.currentIndex = Math.max(0, cur - count);
                    else if (name === "half_down")
                        list.currentIndex = Math.min(n - 1, cur + 8 * count);
                    else if (name === "half_up")
                        list.currentIndex = Math.max(0, cur - 8 * count);
                    else if (name === "first")
                        list.currentIndex = 0;
                    else if (name === "last")
                        list.currentIndex = n - 1;
                    else if (name === "yank" && n > 0)
                        Quickshell.clipboardText = root.rows[cur].value;
                    else if (name === "yank_all" && n > 0)
                        Quickshell.clipboardText = P.asText(root.rows);
                    else if (name === "help")
                        hints.expanded = !hints.expanded;
                }
            }

            GlassPanel {
                id: panel

                anchors.fill: parent
                anchors.margins: popup.inset
                padding: 18

                Item {
                    focus: true
                    Keys.onPressed: event => vimNav.handle(event)
                }

                Column {
                    anchors.fill: parent
                    spacing: 12

                    Text {
                        id: heading

                        text: root.req ? root.req.name + "  ·  " + (root.req.source === "mise" ? "mise tool" : root.req.source === "aur" ? "AUR" : "package") : ""
                        color: Theme.fg
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize + 1
                        font.bold: true
                    }

                    ListView {
                        id: list

                        width: parent.width
                        height: parent.height - heading.height - hints.height - 24
                        clip: true
                        model: root.rows
                        highlightMoveDuration: Theme.dur(120)
                        highlightResizeDuration: 0
                        highlight: Rectangle {
                            radius: 8
                            color: Qt.alpha(Theme.primary, 0.22)
                        }

                        delegate: Row {
                            id: row

                            required property var modelData

                            width: ListView.view.width
                            height: Math.max(30, value.implicitHeight + 10)
                            leftPadding: 10
                            spacing: 12

                            Text {
                                width: 150
                                height: row.height
                                verticalAlignment: Text.AlignVCenter
                                text: row.modelData.label
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                            }

                            Text {
                                id: value

                                width: row.width - 150 - row.spacing - 20
                                height: row.height
                                verticalAlignment: Text.AlignVCenter
                                text: row.modelData.value
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                maximumLineCount: 12
                                elide: Text.ElideRight
                                color: Theme.fg
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 40
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            visible: list.count === 0
                            text: infoProc.running ? "Loading…" : root.error || "no information"
                            color: infoProc.running ? Theme.muted : Theme.urgent
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        }
                    }

                    KeyHints {
                        id: hints

                        nav: vimNav
                        width: parent.width
                        items: [
                            {
                                action: "yank",
                                label: "copy"
                            },
                            {
                                action: "yank_all",
                                label: "copy all"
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
