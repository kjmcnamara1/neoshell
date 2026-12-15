pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import qs.services
import qs.theme
import "../../../services/ai.js" as A

// AI quotas and local usage per agent (today/7d/30d, 30-day stacked bar chart of cost
// or tokens colour-coded by model, and per-model table). h/l or a click on the
// tab switches view, j/k select a provider (quotas) or an agent (usage), Enter
// opens it in a terminal, D makes it the default agent (star on its card; again unsets), r refreshes.
BarPopup {
    id: root

    property string view: "quotas"
    property real statusFade: 1

    Timer {
        interval: 3000
        running: root.statusLines.length > 1 && !Ai.busy
        repeat: true
        onTriggered: fade.restart()
    }

    SequentialAnimation {
        id: fade

        NumberAnimation {
            target: root
            property: "statusFade"
            to: 0
            duration: Theme.dur(180)
        }

        ScriptAction {
            script: root.statusTick++
        }

        NumberAnimation {
            target: root
            property: "statusFade"
            to: 1
            duration: Theme.dur(180)
        }
    }
    // Agents with local usage (nsh-ai-stats `agents`), in quota-provider order.
    readonly property var agents: {
        const a = Ai.stats && Ai.stats.agents ? Ai.stats.agents : {};
        return ["claude", "antigravity", "opencode"].concat(Object.keys(a)).filter((id, i, all) => a[id] && all.indexOf(id) === i);
    }
    readonly property var items: view === "quotas" ? Ai.quotas.map(q => q.id) : agents
    readonly property string agent: items[current] ?? ""
    readonly property var stats: Ai.stats && Ai.stats.agents ? Ai.stats.agents[agent] ?? null : null
    // Unpriced agents (no model with a price) chart tokens instead of cost.
    readonly property bool priced: !!stats && (stats.byModel30 || []).some(m => m.cost !== null)
    // The selected agent's quota windows, for the usage chart's weekly-reset dividers.
    readonly property var quotaWindows: {
        const p = (Ai.quotas || []).filter(q => q.id === agent)[0];
        return p ? p.windows : [];
    }

    // Keep the same agent selected across views where it exists.
    property string picked: ""
    onCurrentChanged: picked = items[current] ?? picked
    onViewChanged: current = Math.max(0, items.indexOf(picked))

    function tint(percent: real): color {
        const lv = A.level(percent, Ai.warnAt, Ai.urgentAt);
        return lv === "urgent" ? Theme.urgent : lv === "warn" ? Theme.warn : Theme.primary;
    }

    function modelColor(slot: int): color {
        switch (slot) {
        case 0:
            return Theme.primary;
        case 1:
            return Theme.ok;
        case 2:
            return Theme.info;
        case 3:
            return Theme.warn;
        case 4:
            return Theme.urgent;
        case 5:
            return Theme.accent2;
        default:
            return Theme.muted;
        }
    }

    // What the header says: an error, "Updating…", or the fullest quota window.
    // It cycles every 3 s through the error (if any), through the fullest quota and facts
    // about local usage (A.insights).
    readonly property var statusLines: (Ai.error !== "" ? [
            {
                text: Ai.error.charAt(0).toUpperCase() + Ai.error.slice(1),
                error: true
            }
        ] : []).concat([Ai.topQuota ? Ai.topQuota.label + " " + Math.round(Ai.topQuota.percent) + "% used" + (Ai.topQuota.resetAt ? "  ·  " + reset(Ai.topQuota.resetAt) : "") : "No quota data"].concat(A.insights(Ai.stats)).map(t => ({
                text: t,
                error: false
            })))
    property int statusTick: 0
    readonly property var statusLine: Ai.busy ? {
        text: "Updating…",
        error: false
    } : statusLines[statusTick % statusLines.length]
    readonly property string statusText: statusLine.text
    readonly property string agentsFile: Paths.env("HOME", "") + "/.agents/AGENTS.md"

    // Open ~/.agents/AGENTS.md in $EDITOR in a terminal (created if missing).
    function editAgents(): void {
        Terminal.run(["sh", "-c", 'mkdir -p "$(dirname "$1")" && exec "${EDITOR:-vi}" "$1"', "sh", agentsFile], []);
    }

    function cost(c: var): string {
        return c === null || c === undefined ? "—" : "$" + Number(c).toFixed(2);
    }

    function reset(at: real): string {
        if (!at)
            return "";
        const mins = Math.max(0, Math.round((at * 1000 - Date.now()) / 60000));
        return "resets in " + (mins >= 1440 ? Math.floor(mins / 1440) + "d " : "") + (mins >= 60 ? Math.floor(mins % 1440 / 60) + "h " : "") + mins % 60 + "m";
    }

    // h/l switch view (Tab stays the bar's next-widget key).
    function key(name: string, count: int): bool {
        if (name === "edit")
            editAgents();
        else if (name === "refresh")
            Ai.refresh();
        else if (name === "make_default" && agent !== "")
            Ai.setDefaultAgent(Ai.defaultAgent === agent ? "" : agent);
        else if (name === "left")
            view = "quotas";
        else if (name === "right")
            view = "usage";
        else
            return false;
        return true;
    }

    // Enter on a provider or agent opens it in a terminal (`[ai] agents`).
    function activate(i: int): void {
        const cmd = Config.get("ai.agents", {})[items[i] ?? ""];
        if (cmd && cmd.length > 0)
            Terminal.run(cmd, []);
    }

    width: Theme.s(420)
    headerIds: ["refresh", "edit"]
    headerLabels: ({
            refresh: "refresh",
            edit: "edit AGENTS.md"
        })
    function headerActivate(id: string): void {
        if (id === "refresh")
            Ai.refresh();
        else
            editAgents();
    }
    spacing: 0
    count: items.length

    hints: {
        const cmd = Config.get("ai.agents", {})[agent];
        return [
            {
                action: view === "quotas" ? "right" : "left",
                label: view === "quotas" ? "usage" : "quotas"
            }
        ].concat(cmd && cmd.length > 0 ? [
            {
                action: "activate",
                label: "open agent"
            }
        ] : []).concat(agent !== "" ? [
            {
                action: "make_default",
                label: Ai.defaultAgent === agent ? "unset default" : "set default"
            }
        ] : []).concat([
            {
                action: "refresh",
                label: "refresh"
            },
            {
                action: "edit",
                label: "edit AGENTS.md"
            },
            {
                action: "close",
                label: "close"
            }
        ]);
    }

    PopupHeader {
        glyph: String.fromCodePoint(0xF06A9) // robot
        glyphColor: Ai.topQuota ? root.tint(Ai.topQuota.percent) : Theme.muted
        title: "Agents"
        status: root.statusText
        statusColor: root.statusLine.error ? Theme.urgent : Theme.muted
        statusOpacity: root.statusFade

        actions: [
            HeaderButton {
                glyph: String.fromCodePoint(0xF0450) // refresh
                busy: Ai.busy
                selected: root.hid === "refresh"
                onClicked: Ai.refresh()
            },
            HeaderButton {
                glyph: String.fromCodePoint(0xF03EB) // pencil
                selected: root.hid === "edit"
                onClicked: root.editAgents()
            }
        ]
    }

    Item {
        width: parent.width
        height: switcher.height + 14

        Row {
            id: switcher

            spacing: 16

            Repeater {
                model: ["quotas", "usage"]

                PopupText {
                    id: tab

                    required property string modelData

                    text: modelData === "quotas" ? "Quotas" : "Usage"
                    size: 2
                    font.bold: root.view === modelData
                    color: root.view === modelData ? Theme.primary : tabMouse.containsMouse ? Theme.fg : Theme.muted

                    MouseArea {
                        id: tabMouse

                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.view = tab.modelData
                    }
                }
            }
        }
    }

    Column {
        width: parent.width
        spacing: 12
        visible: root.view === "quotas"

        PopupText {
            visible: Ai.quotas.length === 0
            text: "No quota data yet"
            color: Theme.muted
        }

        Repeater {
            model: Ai.quotas

            Card {
                id: prov

                required property var modelData
                required property int index

                width: parent.width
                height: 44 + modelData.windows.length * 42
                selected: root.current === index

                Column {
                    anchors.fill: parent
                    spacing: 8

                    Row {
                        spacing: 8

                        // Provider logo (helpers/aiquotas/assets/<id>-logo.svg, vendored
                        // with the quota script); a robot glyph when there is none.
                        Image {
                            id: logo

                            anchors.verticalCenter: parent.verticalCenter
                            width: Theme.fontSize + 5
                            height: width
                            sourceSize.width: width * 2
                            sourceSize.height: height * 2
                            source: Paths.helpersDir + "/aiquotas/assets/" + prov.modelData.id + "-logo.svg"
                            visible: status === Image.Ready
                        }

                        PopupText {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !logo.visible
                            text: "\u{F06A9}"
                            color: Theme.primary
                            size: 4
                        }

                        PopupText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, root.width - Theme.s(90))
                            text: prov.modelData.label + (prov.modelData.plan ? "  ·  " + prov.modelData.plan : "") + (prov.modelData.stale ? "  (stale)" : "") + (prov.modelData.ok ? "" : "  — " + (prov.modelData.message || prov.modelData.status))
                            font.bold: true
                            size: 1
                        }
                    }

                    Repeater {
                        model: prov.modelData.windows

                        Column {
                            id: win

                            required property var modelData

                            width: parent ? parent.width : 0 // null while the Repeater drops it
                            spacing: 4

                            Item {
                                width: parent.width
                                height: 18

                                PopupText {
                                    text: win.modelData.name + "  " + Math.round(win.modelData.percent) + "%"
                                }

                                PopupText {
                                    anchors.right: parent.right
                                    text: root.reset(win.modelData.resetAt)
                                    color: Theme.muted
                                    size: -1
                                }
                            }

                            MeterBar {
                                width: parent.width
                                height: 8
                                value: win.modelData.percent / 100
                                fill: root.tint(win.modelData.percent)
                            }
                        }
                    }
                }

                // Default agent (D): a star in the card's top-right corner.
                PopupText {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: -5
                    anchors.rightMargin: -5
                    visible: Ai.defaultAgent === prov.modelData.id
                    text: "\u{F04CE}" // nf-md-star
                    color: Theme.accent2
                    size: 8
                }
            }
        }
    }

    Column {
        width: parent.width
        spacing: 14
        visible: root.view === "usage"

        Row {
            visible: root.agents.length > 1
            spacing: 6

            Repeater {
                model: root.agents

                Rectangle {
                    id: chip

                    required property string modelData
                    required property int index
                    readonly property bool on: root.current === index

                    width: chipContent.implicitWidth + 20
                    height: chipLabel.implicitHeight + 8
                    radius: height / 2
                    color: Qt.alpha(Theme.primary, on ? 0.22 : chipMouse.containsMouse ? 0.1 : 0)

                    Row {
                        id: chipContent

                        anchors.centerIn: parent
                        spacing: 5

                        PopupText {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: Ai.defaultAgent === chip.modelData
                            text: "\u{F04CE}" // nf-md-star
                            color: Theme.accent2
                            size: 5
                        }

                        PopupText {
                            id: chipLabel

                            anchors.verticalCenter: parent.verticalCenter
                            text: A.label(chip.modelData)
                            color: chip.on ? Theme.fg : Theme.muted
                        }
                    }

                    MouseArea {
                        id: chipMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.current = chip.index
                    }
                }
            }
        }

        PopupText {
            visible: !root.stats
            text: "No usage stats yet"
            color: Theme.muted
        }

        Row {
            visible: !!root.stats
            width: parent.width
            spacing: 12

            Repeater {
                model: [["Today", "today"], ["7 days", "d7"], ["30 days", "d30"]]

                Card {
                    id: total

                    required property var modelData
                    readonly property var t: root.stats ? root.stats[modelData[1]] : null

                    width: (parent.width - 24) / 3
                    height: totalCol.implicitHeight + 2 * padding

                    Column {
                        id: totalCol

                        width: parent.width
                        spacing: 4

                        PopupText {
                            text: total.modelData[0]
                            color: Theme.muted
                        }

                        PopupText {
                            width: parent.width
                            text: !total.t ? "" : root.priced ? root.cost(total.t.cost) : A.compact(total.t.tokens.total)
                            size: 8
                            font.bold: true
                        }

                        PopupText {
                            width: parent.width
                            text: !total.t ? "" : root.priced ? A.compact(total.t.tokens.total) + " tokens" : "tokens"
                            color: Theme.muted
                            size: -1
                        }

                        PopupText {
                            width: parent.width
                            text: !total.t ? "" : total.t.messages + " msgs"
                            color: Theme.muted
                            size: -1
                        }
                    }
                }
            }
        }

        Card {
            visible: !!root.stats
            width: parent.width
            height: 110

            PopupText {
                text: (root.priced ? "Cost" : "Tokens") + " per day, 30 days" + (spark.resetDays.length > 0 ? " · weekly resets" : "")
                color: Theme.muted
                size: -1
            }

            Row {
                id: spark

                readonly property var chart: A.dailyStacks(root.stats ? root.stats.daily30 : [], root.stats ? root.stats.byModel30 : [], root.priced, 6)
                readonly property var resetDays: A.weeklyResetDays(root.quotaWindows, spark.chart.days.map(d => d.date), root.agent)

                anchors.bottom: parent.bottom
                width: parent.width
                height: parent.height - 24
                spacing: 2

                Repeater {
                    model: spark.chart.days

                    Item {
                        id: bar

                        required property var modelData
                        required property int index
                        readonly property real barH: modelData.segments.length > 0 ? Math.max(2, height * modelData.total / spark.chart.peak) : 0
                        readonly property bool resetBefore: spark.resetDays.indexOf(index) >= 0

                        width: (spark.width - 58) / 30
                        height: spark.height

                        Rectangle {
                            visible: bar.modelData.segments.length === 0
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 1
                            radius: 1
                            color: Qt.alpha(Theme.muted, 0.35)
                        }

                        Column {
                            visible: bar.modelData.segments.length > 0
                            anchors.bottom: parent.bottom
                            width: parent.width

                            Repeater {
                                model: bar.modelData.segments

                                Rectangle {
                                    id: seg

                                    required property var modelData
                                    required property int index

                                    width: parent.width
                                    height: bar.barH * modelData.share
                                    topLeftRadius: index === 0 ? 2 : 0
                                    topRightRadius: index === 0 ? 2 : 0
                                    bottomLeftRadius: index === bar.modelData.segments.length - 1 ? 2 : 0
                                    bottomRightRadius: index === bar.modelData.segments.length - 1 ? 2 : 0
                                    color: root.modelColor(modelData.slot)
                                }
                            }
                        }

                        // Weekly reset before this bar: a divider in the gap before it.
                        Rectangle {
                            visible: bar.resetBefore
                            x: -1.5
                            width: 1
                            height: parent.height
                            color: Qt.alpha(Theme.urgent, 0.5)
                        }
                    }
                }
            }
        }

        Column {
            visible: !!root.stats
            width: parent.width
            spacing: 4

            Repeater {
                model: root.stats && root.stats.byModel30 ? [null].concat(root.stats.byModel30.slice(0, 6)) : []

                Row {
                    id: mrow

                    required property var modelData
                    required property int index
                    readonly property bool head: modelData === null

                    width: parent.width

                    Item {
                        width: parent.width * 0.4
                        height: modelName.implicitHeight

                        Rectangle {
                            id: swatch

                            visible: !mrow.head
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: root.modelColor(mrow.index - 1)
                        }

                        PopupText {
                            id: modelName

                            anchors.left: mrow.head ? parent.left : swatch.right
                            anchors.leftMargin: mrow.head ? 0 : 6
                            anchors.right: parent.right
                            text: mrow.head ? "Model (30 days)" : mrow.modelData.model
                            color: mrow.head ? Theme.muted : Theme.fg
                        }
                    }

                    PopupText {
                        width: parent.width * 0.15
                        horizontalAlignment: Text.AlignRight
                        text: mrow.head ? "input" : A.compact(mrow.modelData.tokens.input)
                        color: Theme.muted
                    }

                    PopupText {
                        width: parent.width * 0.15
                        horizontalAlignment: Text.AlignRight
                        text: mrow.head ? "output" : A.compact(mrow.modelData.tokens.output)
                        color: Theme.muted
                    }

                    PopupText {
                        width: parent.width * 0.15
                        horizontalAlignment: Text.AlignRight
                        text: mrow.head ? "cache" : A.compact(mrow.modelData.tokens.cache_read + mrow.modelData.tokens.cache_write)
                        color: Theme.muted
                    }

                    PopupText {
                        width: parent.width * 0.15
                        horizontalAlignment: Text.AlignRight
                        text: mrow.head ? "cost" : root.cost(mrow.modelData.cost)
                        color: mrow.head ? Theme.muted : Theme.fg
                    }
                }
            }
        }
    }
}
