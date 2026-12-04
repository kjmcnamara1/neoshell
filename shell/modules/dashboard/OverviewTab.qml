pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs.config
import qs.services
import qs.theme
import "../../services/ai.js" as A

// Clock + date, weather now and next hours, the playing media, AI quotas.
// j/k (inner) select a card, Enter jumps to its tab.
DashTab {
    id: root

    readonly property var cards: ["calendar", "weather", "media", "ai"]
    property int sel: 0
    readonly property MprisPlayer player: {
        const all = Mpris.players.values; // qmllint disable missing-property
        return all.find(p => p.isPlaying) ?? all[0] ?? null;
    }
    readonly property string deg: Weather.units === "imperial" ? "°F" : "°C"

    function tint(percent: real): color {
        const lv = A.level(percent, Ai.warnAt, Ai.urgentAt);
        return lv === "urgent" ? Theme.urgent : lv === "warn" ? Theme.warn : Theme.accent;
    }

    function key(action: string, inner: bool): void {
        if (!inner)
            return;
        if (action === "down" || action === "right")
            sel = Math.min(cards.length - 1, sel + 1);
        else if (action === "up" || action === "left")
            sel = Math.max(0, sel - 1);
        else if (action === "activate")
            dash.goTo(cards[sel]);
    }

    hints: inner ? [
        {
            action: "down",
            label: "card"
        },
        {
            action: "activate",
            label: "open"
        }
    ] : []

    SystemClock {
        id: clock

        precision: SystemClock.Seconds
    }

    Row {
        anchors.fill: parent
        spacing: 14

        Column {
            width: (parent.width - 14) / 2
            height: parent.height
            spacing: 14

            Card {
                width: parent.width
                height: (parent.height - 14) * 0.45
                selected: root.inner && root.sel === 0

                Column {
                    anchors.centerIn: parent
                    spacing: 4

                    DashText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDateTime(clock.date, Config.get("dashboard.clock", "HH:mm"))
                        size: 44
                        font.bold: true
                    }

                    DashText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDateTime(clock.date, Config.get("dashboard.date", "dddd, d MMMM yyyy"))
                        size: 3
                    }
                }
            }

            Card {
                width: parent.width
                height: (parent.height - 14) * 0.55
                selected: root.inner && root.sel === 1

                Column {
                    anchors.fill: parent
                    spacing: 10
                    visible: Weather.ready

                    Row {
                        spacing: 14

                        DashText {
                            text: Weather.ready ? Weather.icon(Weather.current.code, Weather.current.isDay) : ""
                            size: 26
                            color: Theme.accent
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter

                            DashText {
                                text: Weather.ready ? Math.round(Weather.current.temp) + root.deg + "  " + Weather.describe(Weather.current.code) : ""
                                size: 4
                                font.bold: true
                            }

                            DashText {
                                text: Location.city
                                color: Theme.muted
                            }
                        }
                    }

                    Row {
                        spacing: 0
                        width: parent.width

                        Repeater {
                            model: Weather.hourly.slice(1, 7)

                            Column {
                                id: hour

                                required property var modelData

                                width: parent.width / 6
                                spacing: 2

                                DashText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: hour.modelData.time.slice(11, 16)
                                    color: Theme.muted
                                    size: -2
                                }

                                DashText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Weather.icon(hour.modelData.code, true)
                                    size: 4
                                }

                                DashText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Math.round(hour.modelData.temp) + "°"
                                }
                            }
                        }
                    }
                }

                DashText {
                    anchors.centerIn: parent
                    visible: !Weather.ready
                    text: Weather.configured ? "Weather loading…" : "Weather not configured ([weather])"
                    color: Theme.muted
                }
            }
        }

        Column {
            width: (parent.width - 14) / 2
            height: parent.height
            spacing: 14

            Card {
                width: parent.width
                height: (parent.height - 14) / 2
                selected: root.inner && root.sel === 2

                Row {
                    anchors.fill: parent
                    spacing: 14
                    visible: root.player !== null

                    Image {
                        width: status === Image.Ready ? parent.height : 0
                        height: parent.height
                        visible: status === Image.Ready
                        source: root.player ? root.player.trackArtUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 256
                        sourceSize.height: 256
                    }

                    Column {
                        width: parent.width - parent.children[0].width - 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        DashText {
                            width: parent.width
                            text: root.player ? (root.player.trackTitle || root.player.identity) : ""
                            size: 2
                            font.bold: true
                        }

                        DashText {
                            width: parent.width
                            text: root.player ? [root.player.trackArtist, root.player.trackAlbum].filter(s => s).join(" · ") : ""
                            color: Theme.muted
                        }

                        DashText {
                            text: root.player ? String.fromCodePoint(root.player.isPlaying ? 0xF040A : 0xF03E4) + "  " + root.player.identity : ""
                            color: Theme.accent
                        }
                    }
                }

                DashText {
                    anchors.centerIn: parent
                    visible: root.player === null
                    text: "Nothing playing"
                    color: Theme.muted
                }
            }

            Card {
                width: parent.width
                height: (parent.height - 14) / 2
                selected: root.inner && root.sel === 3

                Column {
                    anchors.fill: parent
                    spacing: 8

                    DashText {
                        text: String.fromCodePoint(0xF06A9) + "  AI quotas"
                        font.bold: true
                    }

                    Repeater {
                        model: [].concat(...Ai.quotas.map(p => p.windows.map(w => ({
                                        label: p.label + " · " + w.name,
                                        percent: w.percent
                                    }))))

                        Column {
                            id: quota

                            required property var modelData

                            width: parent.width
                            spacing: 3

                            DashText {
                                width: parent.width
                                text: quota.modelData.label + "  " + Math.round(quota.modelData.percent) + "%"
                                size: -1
                            }

                            Bars {
                                width: parent.width
                                value: quota.modelData.percent / 100
                                fill: root.tint(quota.modelData.percent)
                            }
                        }
                    }

                    DashText {
                        visible: Ai.quotas.length === 0
                        text: Ai.error || "No quota data yet"
                        color: Theme.muted
                    }
                }
            }
        }
    }
}
