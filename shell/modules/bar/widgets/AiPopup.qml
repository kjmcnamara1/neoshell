pragma ComponentBehavior: Bound

import QtQuick
import qs.config
import qs.services
import qs.theme
import "../../../services/ai.js" as A

// AI quotas and local Claude Code usage (today/7d/30d, 30-day cost
// sparkline, per-model table). h/l or a click on the tab switches view,
// j/k select a provider, Enter opens its agent in a terminal, r refreshes.
BarPopup {
    id: root

    property string view: "quotas"
    readonly property var stats: Ai.stats

    function tint(percent: real): color {
        const lv = A.level(percent, Ai.warnAt, Ai.urgentAt);
        return lv === "urgent" ? Theme.urgent : lv === "warn" ? Theme.warn : Theme.primary;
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
        if (name === "refresh")
            Ai.refresh();
        else if (name === "left")
            view = "quotas";
        else if (name === "right")
            view = "usage";
        else
            return false;
        return true;
    }

    // Enter on a provider opens its agent in a terminal (`[ai] agents`).
    function activate(i: int): void {
        const q = view === "quotas" ? Ai.quotas[i] : null;
        const cmd = q ? Config.get("ai.agents", {})[q.id] : null;
        if (cmd && cmd.length > 0)
            Terminal.run(cmd, []);
    }

    width: Theme.s(460)
    spacing: 0
    count: view === "quotas" ? Ai.quotas.length : 0

    hints: [
        {
            action: view === "quotas" ? "right" : "left",
            label: view === "quotas" ? "usage" : "quotas"
        },
        {
            action: "activate",
            label: "open agent"
        },
        {
            action: "refresh",
            label: "refresh"
        },
        {
            action: "close",
            label: "close"
        }
    ]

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

        PopupText {
            anchors.right: parent.right
            text: Ai.error
            color: Theme.urgent
            size: -1
            width: parent.width / 2
            horizontalAlignment: Text.AlignRight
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

                            width: parent.width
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
            }
        }
    }

    Column {
        width: parent.width
        spacing: 14
        visible: root.view === "usage"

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
                    height: 100

                    Column {
                        spacing: 4

                        PopupText {
                            text: total.modelData[0]
                            color: Theme.muted
                        }

                        PopupText {
                            text: total.t ? root.cost(total.t.cost) : ""
                            size: 8
                            font.bold: true
                        }

                        PopupText {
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

            PopupText {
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
                            color: Theme.primary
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

                    PopupText {
                        width: parent.width * 0.4
                        text: mrow.head ? "Model (30 days)" : mrow.modelData.model
                        color: mrow.head ? Theme.muted : Theme.fg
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
