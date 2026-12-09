pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.services
import qs.components
import "windowinfo.js" as W

// Everything niri knows about a window, plus /proc info.
// nsh windowinfo focused|pick|toggle|close. NORMAL-only VimNav: [keys.normal]
// plus [keys.windowinfo] (yank_all, pick).
Scope {
    id: root

    property bool open: false
    property var win: null
    property var proc: null
    property bool reopen: false // pick: what to do on cancel
    readonly property var rows: W.rows(win, Compositor.workspaces, proc)

    function query(mode: string): void {
        // shortcut: umbriel has no pick-window, so pick shows the focused window; add a click picker if wanted
        if (Compositor.umbriel) {
            show(Compositor.focusedWindow);
            return;
        }
        if (niriMsg.running)
            return;
        reopen = open;
        if (mode === "pick-window")
            open = false; // else the click lands on the popup
        niriMsg.mode = mode;
        niriMsg.running = true;
    }

    function show(w): void {
        win = w;
        proc = null;
        if (w && Number.isInteger(w.pid)) {
            procRead.command = ["sh", "-c", 'readlink "/proc/$1/exe"; tr "\\0" " " <"/proc/$1/cmdline"; echo; readlink "/proc/$1/cwd"', "sh", String(w.pid)];
            procRead.running = true;
        }
        open = true;
    }

    IpcHandler {
        target: "windowinfo"

        function focused(): void {
            root.query("focused-window");
        }

        function pick(): void {
            root.query("pick-window");
        }

        function toggle(): void {
            if (root.open)
                root.open = false;
            else
                root.query("focused-window");
        }

        function close(): void {
            root.open = false;
        }
    }

    Process {
        id: niriMsg

        property string mode: "focused-window"

        command: ["niri", "msg", "-j", mode]
        stdout: StdioCollector {
            onStreamFinished: {
                let w = null;
                try {
                    w = JSON.parse(text);
                } catch (e) {
                    console.warn("windowinfo: bad niri output:", text);
                }
                if (w || niriMsg.mode === "focused-window")
                    root.show(w);
                else
                    root.open = root.reopen; // pick cancelled
            }
        }
    }

    Process {
        id: procRead

        stdout: StdioCollector {
            onStreamFinished: root.proc = W.parseProc(text)
        }
    }

    GlassLoader {
        open: root.open

        GlassWindow {
            id: popup

            module: "windowinfo"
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
                onCloseRequested: root.open = false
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
                        Quickshell.clipboardText = W.asText(root.rows);
                    else if (name === "pick")
                        root.query("pick-window");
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

                        text: "Window info"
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
                                width: 130
                                height: row.height
                                verticalAlignment: Text.AlignVCenter
                                text: row.modelData.label
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                            }

                            Text {
                                id: value

                                width: row.width - 130 - row.spacing - 20
                                height: row.height
                                verticalAlignment: Text.AlignVCenter
                                text: row.modelData.value
                                wrapMode: Text.WrapAnywhere
                                maximumLineCount: 4
                                elide: Text.ElideRight
                                color: Theme.fg
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: list.count === 0
                            text: "no focused window"
                            color: Theme.muted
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
                                action: "pick",
                                label: "pick window"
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
