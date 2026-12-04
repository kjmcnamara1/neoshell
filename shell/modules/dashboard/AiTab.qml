pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme
import "../../services/ai.js" as A

// AI quotas (j/k select a card) and local Claude Code usage (today/7d/30d,
// 30-day cost sparkline, per-model table). Tab switches view, r refreshes.
DashTab {
    id: root

    property string view: "quotas"
    property int sel: 0
    readonly property var stats: Ai.stats

    function tint(percent: real): color {
        const lv = A.level(percent, Ai.warnAt, Ai.urgentAt);
        return lv === "urgent" ? Theme.urgent : lv === "warn" ? Theme.warn : Theme.accent;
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

    function key(action: string, inner: bool): void {
        if (action === "refresh")
            Ai.refresh();
        else if (action === "next_section" || action === "prev_section")
            view = view === "quotas" ? "usage" : "quotas";
        else if (inner && view === "quotas" && action === "down")
            sel = Math.min(Ai.quotas.length - 1, sel + 1);
        else if (inner && view === "quotas" && action === "up")
            sel = Math.max(0, sel - 1);
    }

    hints: [
        {
            action: "next_section",
            label: view === "quotas" ? "usage" : "quotas"
        },
        {
            action: "refresh",
            label: "refresh"
        }
    ]

    Row {
        id: switcher

        spacing: 16

        Repeater {
            model: ["quotas", "usage"]

            DashText {
                required property string modelData

                text: modelData === "quotas" ? "Quotas" : "Usage"
                size: 2
                font.bold: root.view === modelData
                color: root.view === modelData ? Theme.accent : Theme.muted
            }
        }
    }

    DashText {
        anchors.right: parent.right
        text: Ai.error
        color: Theme.urgent
        size: -1
        width: parent.width / 2
        horizontalAlignment: Text.AlignRight
    }

    Column {
        anchors.top: switcher.bottom
        anchors.topMargin: 14
        width: parent.width
        spacing: 12
        visible: root.view === "quotas"

        DashText {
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
                selected: root.inner && root.sel === index

                Column {
                    anchors.fill: parent
                    spacing: 8

                    DashText {
                        text: prov.modelData.label + (prov.modelData.plan ? "  ·  " + prov.modelData.plan : "") + (prov.modelData.stale ? "  (stale)" : "") + (prov.modelData.ok ? "" : "  — " + (prov.modelData.message || prov.modelData.status))
                        font.bold: true
                        size: 1
                    }

                    Repeater {
                        model: prov.modelData.windows

                        Column {
                            id: win

                            required property var modelData

                            width: parent.width
                            spacing: 4

                            Item {
                                width: parent.width
                                height: 18

                                DashText {
                                    text: win.modelData.name + "  " + Math.round(win.modelData.percent) + "%"
                                }

                                DashText {
                                    anchors.right: parent.right
                                    text: root.reset(win.modelData.resetAt)
                                    color: Theme.muted
                                    size: -1
                                }
                            }

                            Bars {
                                width: parent.width
                                height: 8
                                value: win.modelData.percent / 100
                                fill: root.tint(win.modelData.percent)
                            }
                        }
                    }
                }
            }
        }
    }

    Column {
        anchors.top: switcher.bottom
        anchors.topMargin: 14
        width: parent.width
        spacing: 14
        visible: root.view === "usage"

        DashText {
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
                    height: 100

                    Column {
                        spacing: 4

                        DashText {
                            text: total.modelData[0]
                            color: Theme.muted
                        }

                        DashText {
                            text: total.t ? root.cost(total.t.cost) : ""
                            size: 8
                            font.bold: true
                        }

                        DashText {
                            text: total.t ? A.compact(total.t.tokens.total) + " tokens · " + total.t.messages + " msgs" : ""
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

            DashText {
                text: "Cost per day, 30 days"
                color: Theme.muted
                size: -1
            }

            Row {
                id: spark

                readonly property var days: root.stats && root.stats.daily30 ? root.stats.daily30 : []
                readonly property real peak: Math.max(0.01, ...days.map(d => d.cost || 0))

                anchors.bottom: parent.bottom
                width: parent.width
                height: parent.height - 24
                spacing: 2

                Repeater {
                    model: spark.days

                    Item {
                        id: bar

                        required property var modelData

                        width: (spark.width - 58) / 30
                        height: spark.height

                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Math.max(1, parent.height * (bar.modelData.cost || 0) / spark.peak)
                            radius: 2
                            color: Theme.accent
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
                    readonly property bool head: modelData === null

                    width: parent.width

                    DashText {
                        width: parent.width * 0.4
                        text: mrow.head ? "Model (30 days)" : mrow.modelData.model
                        color: mrow.head ? Theme.muted : Theme.fg
                    }

                    DashText {
                        width: parent.width * 0.15
                        horizontalAlignment: Text.AlignRight
                        text: mrow.head ? "input" : A.compact(mrow.modelData.tokens.input)
                        color: Theme.muted
                    }

                    DashText {
                        width: parent.width * 0.15
                        horizontalAlignment: Text.AlignRight
                        text: mrow.head ? "output" : A.compact(mrow.modelData.tokens.output)
                        color: Theme.muted
                    }

                    DashText {
                        width: parent.width * 0.15
                        horizontalAlignment: Text.AlignRight
                        text: mrow.head ? "cache" : A.compact(mrow.modelData.tokens.cache_read + mrow.modelData.tokens.cache_write)
                        color: Theme.muted
                    }

                    DashText {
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
