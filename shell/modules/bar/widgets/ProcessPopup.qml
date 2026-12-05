pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.components
import qs.config
import qs.services
import qs.theme

// CPU or memory monitor: usage figures over a usage graph, then a scrollable
// process list (icon, name, value, pid) sorted by `kind`. x / dd sends SIGTERM
// to the selected process, X SIGKILL; y copies its pid; / filters by name,
// command line or pid (Enter or Esc back to the list; the filter stays).
// Processes come from helpers/nsh-procs while the popup is open.
BarPopup {
    id: root

    property string kind: "mem" // "mem" | "cpu"
    property var sample: null
    property string filter: ""
    property bool filtering: false
    readonly property string needle: filter.trim().toLowerCase()
    readonly property var procs: sample ? sample.procs.filter(p => needle === "" || p.name.toLowerCase().includes(needle) || p.cmd.toLowerCase().includes(needle) || String(p.pid) === needle).sort((a, b) => b[kind] - a[kind]) : []
    readonly property real usage: kind === "cpu" ? SysStats.cpu : SysStats.mem
    readonly property color levelColor: {
        const lv = SysStats.level(kind, usage);
        return lv === "urgent" ? Theme.urgent : lv === "warn" ? Theme.warn : Theme.primary;
    }
    property string status: ""
    property int selPid: -1 // the selection follows its process across re-sorts

    onCurrentChanged: selPid = procs[current] ? procs[current].pid : -1
    onProcsChanged: {
        const i = procs.findIndex(p => p.pid === selPid);
        if (i >= 0)
            current = i;
    }

    function signal(sig: string): void {
        const p = procs[current];
        if (!p)
            return;
        Quickshell.execDetached(["kill", "-" + sig, String(p.pid)]);
        status = sig + " → " + p.name + " (" + p.pid + ")";
    }

    function key(name: string, count: int): bool {
        if (name === "insert") {
            filtering = true;
            nav.mode = "insert";
            filterField.forceActiveFocus();
        } else if (name === "activate" && nav.mode === "insert")
            nav.mode = "normal";
        else if (name === "dismiss")
            signal("TERM");
        else if (name === "kill")
            signal("KILL");
        else if (name === "yank" && procs[current])
            Quickshell.clipboardText = String(procs[current].pid);
        else if (name === "half_down" || name === "half_up")
            current = Math.max(0, Math.min(root.count - 1, current + (name === "half_down" ? 10 : -10)));
        else
            return false;
        return true;
    }

    function value(p: var): string {
        return kind === "cpu" ? (p.cpu * 100).toFixed(1) + "%" : p.mem >= 1073741824 ? SysStats.gib(p.mem) + " G" : Math.round(p.mem / 1048576) + " M";
    }

    function icon(p: var): string {
        const e = DesktopEntries.heuristicLookup(p.name);
        return Quickshell.iconPath(e ? e.icon : p.name, true);
    }

    width: Theme.s(420)
    spacing: 8
    count: procs.length
    hasInput: filtering
    hints: [
        {
            action: "down",
            label: "move"
        },
        {
            action: "dismiss",
            label: "terminate"
        },
        {
            action: "kill",
            label: "kill"
        },
        {
            action: "yank",
            label: "copy pid"
        },
        {
            action: "insert",
            label: "filter"
        },
        {
            action: "close",
            label: "close"
        }
    ]

    Process {
        running: true
        command: [Paths.helper("nsh-procs"), "watch", "--interval", "2", "--limit", "80"]
        stdout: SplitParser {
            onRead: line => {
                try {
                    root.sample = JSON.parse(line);
                } catch (e) {
                    console.warn("nsh-procs:", e);
                }
            }
        }
    }

    // Usage figures over the graph.
    Item {
        width: parent.width
        height: 92

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: Qt.alpha(Theme.fg, 0.04)
            clip: true

            Sparkline {
                anchors.fill: parent
                values: root.kind === "cpu" ? SysStats.cpuHistory : SysStats.memHistory
                capacity: SysStats.historySize
                color: root.levelColor
            }
        }

        Column {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            PopupText {
                text: root.kind === "cpu" ? Math.round(SysStats.cpu * 100) + "% CPU" : SysStats.gib(SysStats.memory.used) + " / " + SysStats.gib(SysStats.memory.total) + " GiB"
                size: 8
                font.bold: true
                color: root.levelColor
            }

            PopupText {
                text: root.kind === "cpu" ? "load across all cores" : "swap " + SysStats.gib(SysStats.memory.swapUsed) + " / " + SysStats.gib(SysStats.memory.swapTotal) + " GiB"
                color: Theme.muted
            }
        }
    }

    Rectangle {
        visible: root.filtering || root.filter !== ""
        width: parent.width
        height: Theme.s(32)
        radius: height / 2
        color: Qt.alpha(Theme.bg, 0.45)
        border.width: 1
        border.color: filterField.activeFocus ? Theme.primary : Qt.alpha(Theme.fg, 0.12)

        VimTextField {
            id: filterField

            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            verticalAlignment: TextInput.AlignVCenter
            nav: root.nav
            color: Theme.fg
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            onTextChanged: {
                root.filter = text;
                root.current = 0;
            }

            PopupText {
                anchors.verticalCenter: parent.verticalCenter
                visible: filterField.text === ""
                text: "Filter by name, command or pid"
                color: Theme.muted
            }
        }
    }

    Row {
        width: parent.width
        height: 20

        PopupText {
            width: 30
            text: ""
        }

        PopupText {
            width: parent.width - 30 - 80 - 70
            text: "PROCESS"
            size: -2
            color: Theme.muted
        }

        PopupText {
            width: 80
            horizontalAlignment: Text.AlignRight
            text: root.kind === "cpu" ? "CPU" : "MEM"
            size: -2
            color: Theme.muted
        }

        PopupText {
            width: 70
            horizontalAlignment: Text.AlignRight
            text: "PID"
            size: -2
            color: Theme.muted
        }
    }

    ListView {
        id: list

        x: -Theme.popupPadding
        width: parent.width + 2 * Theme.popupPadding
        height: 340
        clip: true
        model: root.procs
        currentIndex: root.current
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
        boundsBehavior: Flickable.StopAtBounds

        delegate: Rectangle {
            id: row

            required property var modelData
            required property int index

            width: list.width
            height: Theme.s(28)
            color: Qt.alpha(Theme.primary, index === root.current || rowMouse.containsMouse ? 0.2 : 0)

            Row {
                anchors.fill: parent
                anchors.leftMargin: Theme.popupPadding
                anchors.rightMargin: Theme.popupPadding

                Item {
                    width: 30
                    height: parent.height

                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: 16
                        source: root.icon(row.modelData)
                    }
                }

                PopupText {
                    width: parent.width - 30 - 80 - 70
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.name
                    elide: Text.ElideRight
                }

                PopupText {
                    width: 80
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    text: root.value(row.modelData)
                }

                PopupText {
                    width: 70
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    text: row.modelData.pid
                    color: Theme.muted
                }
            }

            MouseArea {
                id: rowMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.current = row.index
            }
        }
    }

    PopupText {
        visible: root.status !== ""
        text: root.status
        color: Theme.muted
        size: -1
    }
}
