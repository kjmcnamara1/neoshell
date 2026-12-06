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
// process list (icon, name, value, pid) sorted by `kind`. Processes group by
// app (a toggles, kept in ShellState `procsGrouped`): l / Enter expands an app,
// h collapses it (from a child too). x / dd sends SIGTERM to the selected
// process or every process of the selected app, X SIGKILL; y copies the pid;
// / filters by name, command line or pid (Enter or Esc back to the list; the
// filter stays). Processes come from helpers/nsh-procs while the popup is open.
BarPopup {
    id: root

    property string kind: "mem" // "mem" | "cpu"
    property var sample: null
    property string filter: ""
    property bool filtering: false
    readonly property string needle: filter.trim().toLowerCase()
    readonly property bool grouped: ShellState.get("procsGrouped", true) !== false
    property var expanded: ({}) // app pid -> true
    readonly property var appsByPid: {
        const m = {};
        for (const a of sample && sample.apps ? sample.apps : [])
            m[a.pid] = a;
        return m;
    }
    // Rows: {key, depth, proc} or {key, depth: 0, app, members}.
    readonly property var rows: {
        const byKind = (a, b) => b[kind] - a[kind];
        const procs = sample ? sample.procs.slice().sort(byKind) : [];
        if (!grouped)
            return procs.filter(matches).map(p => ({
                        key: "p" + p.pid,
                        depth: 0,
                        proc: p
                    }));
        const members = {};
        for (const p of procs)
            (members[p.app] = members[p.app] || []).push(p);
        const out = [];
        for (const a of Object.values(appsByPid).sort(byKind)) {
            const ms = members[a.pid] || [];
            if (ms.length === 1) {
                if (matches(ms[0]))
                    out.push({
                        key: "p" + ms[0].pid,
                        depth: 0,
                        proc: ms[0]
                    });
                continue;
            }
            const own = needle === "" || appLabel(a).toLowerCase().includes(needle) || a.name.toLowerCase().includes(needle);
            const hits = own ? ms : ms.filter(matches);
            if (hits.length === 0)
                continue;
            out.push({
                key: "a" + a.pid,
                depth: 0,
                app: a,
                members: ms
            });
            if (expanded[a.pid])
                for (const p of hits)
                    out.push({
                        key: "p" + p.pid,
                        depth: 1,
                        proc: p
                    });
        }
        return out;
    }
    readonly property real usage: kind === "cpu" ? SysStats.cpu : SysStats.mem
    readonly property color levelColor: {
        const lv = SysStats.level(kind, usage);
        return lv === "urgent" ? Theme.urgent : lv === "warn" ? Theme.warn : Theme.primary;
    }
    property string status: ""
    property string selKey: "" // the selection follows its row across re-sorts

    onCurrentChanged: selKey = rows[current] ? rows[current].key : ""
    onRowsChanged: {
        const i = rows.findIndex(r => r.key === selKey);
        if (i >= 0)
            current = i;
    }

    function matches(p: var): bool {
        return needle === "" || p.name.toLowerCase().includes(needle) || p.cmd.toLowerCase().includes(needle) || String(p.pid) === needle;
    }

    function setExpanded(pid: int, on: bool): void {
        const e = Object.assign({}, expanded);
        if (on)
            e[pid] = true;
        else
            delete e[pid];
        expanded = e;
    }

    function signal(sig: string): void {
        const r = rows[current];
        if (!r)
            return;
        const pids = r.app ? r.members.map(p => String(p.pid)) : [String(r.proc.pid)];
        Quickshell.execDetached(["kill", "-" + sig].concat(pids));
        status = sig + " → " + (r.app ? appLabel(r.app) + " (" + pids.length + " processes)" : r.proc.name + " (" + r.proc.pid + ")");
    }

    function activate(i: int): void {
        const r = rows[i];
        if (r && r.app)
            setExpanded(r.app.pid, !expanded[r.app.pid]);
    }

    function adjust(i: int, delta: int): void {
        const r = rows[i];
        if (r && r.app)
            setExpanded(r.app.pid, delta > 0);
        else if (r && r.depth > 0 && delta < 0) {
            current = rows.findIndex(x => x.key === "a" + r.proc.app);
            setExpanded(r.proc.app, false);
        }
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
        else if (name === "group")
            ShellState.set("procsGrouped", !grouped);
        else if (name === "yank" && rows[current])
            Quickshell.clipboardText = String(rows[current].app ? rows[current].app.pid : rows[current].proc.pid);
        else if (name === "half_down" || name === "half_up")
            current = Math.max(0, Math.min(root.count - 1, current + (name === "half_down" ? 10 : -10)));
        else
            return false;
        return true;
    }

    function value(p: var): string {
        return kind === "cpu" ? (p.cpu * 100).toFixed(1) + "%" : p.mem >= 1073741824 ? SysStats.gib(p.mem) + " G" : Math.round(p.mem / 1048576) + " M";
    }

    // Desktop entries by the last segment of a reverse-DNS id
    // (com.mitchellh.ghostty -> ghostty) and by their Exec binary, for
    // processes heuristicLookup misses.
    readonly property var entriesByExe: {
        const m = {};
        for (const e of DesktopEntries.applications.values) { // qmllint disable missing-property
            const bin = e.command.length > 0 ? String(e.command[0]).split("/").pop() : "";
            if (bin && !(bin in m))
                m[bin] = e;
            const last = e.id.split(".").pop().toLowerCase();
            if (e.id.includes(".") && !(last in m))
                m[last] = e;
        }
        return m;
    }

    function entry(name: string): var {
        return name ? DesktopEntries.heuristicLookup(name) || entriesByExe[name] || entriesByExe[name.toLowerCase()] || null : null;
    }

    function appLabel(a: var): string {
        const e = entry(a.name);
        return e ? e.name : a.name;
    }

    // A process shows its app's icon (a browser's renderers, a terminal's
    // shells), falling back to its own, then to a generic executable icon.
    function icon(r: var): string {
        const a = r.app || appsByPid[r.proc.app];
        const e = (a ? entry(a.name) : null) || entry(r.proc ? r.proc.name : "");
        return Quickshell.iconPath(e ? e.icon : r.app ? r.app.name : r.proc.name, true) || Quickshell.iconPath("application-x-executable", true);
    }

    function label(r: var): string {
        return r.app ? appLabel(r.app) : r.proc.name;
    }

    // Muted text after the label: an app's process count; in the flat list,
    // the app a process belongs to.
    function detail(r: var): string {
        if (r.app)
            return String(r.members.length);
        const a = appsByPid[r.proc.app];
        if (grouped || !a || a.pid === r.proc.pid)
            return "";
        const l = appLabel(a);
        return l === r.proc.name ? "" : l;
    }

    width: Theme.s(420)
    spacing: 8
    count: rows.length
    hasInput: filtering
    hints: [
        {
            action: "down",
            label: "move"
        },
        {
            action: "right",
            label: "expand"
        },
        {
            action: "group",
            label: root.grouped ? "ungroup" : "group"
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
    ].filter(h => h.action !== "right" || root.grouped)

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
        model: root.rows
        currentIndex: root.current
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
        boundsBehavior: Flickable.StopAtBounds

        delegate: Rectangle {
            id: row

            required property var modelData
            required property int index
            readonly property var app: modelData.app ?? null
            readonly property int indent: modelData.depth * 18

            width: list.width
            height: Theme.s(28)
            color: Qt.alpha(Theme.primary, index === root.current || rowMouse.containsMouse ? 0.2 : 0)

            Row {
                anchors.fill: parent
                anchors.leftMargin: Theme.popupPadding + row.indent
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

                Item {
                    width: parent.width - 30 - 80 - 70
                    height: parent.height

                    PopupText {
                        id: name

                        width: Math.min(implicitWidth, parent.width - (chev.visible ? chev.width + 6 : 0))
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.label(row.modelData)
                        elide: Text.ElideRight
                    }

                    PopupText {
                        id: detail

                        anchors.left: name.right
                        anchors.leftMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, parent.width - name.width - 6 - (chev.visible ? chev.width + 6 : 0))
                        text: root.detail(row.modelData)
                        color: Theme.muted
                        elide: Text.ElideRight
                    }

                    Text {
                        id: chev

                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.app !== null
                        text: row.app && root.expanded[row.app.pid] ? "\u{F0140}" : "\u{F0142}" // chevron-down / -right
                        color: Qt.alpha(Theme.muted, 0.8)
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize
                    }
                }

                PopupText {
                    width: 80
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    text: root.value(row.app ?? row.modelData.proc)
                }

                PopupText {
                    width: 70
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    text: row.app ? row.app.pid : row.modelData.proc.pid
                    color: Theme.muted
                }
            }

            MouseArea {
                id: rowMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                    if (row.index === root.current)
                        root.activate(row.index);
                    root.current = row.index;
                }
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
