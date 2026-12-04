pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// City, current conditions, the next 24 hours and 7 days, in Weather's units.
// No inner selection (dashnav: not enterable).
DashTab {
    id: root

    readonly property bool imperial: Weather.units === "imperial"
    readonly property string deg: imperial ? "°F" : "°C"

    function day(date: string): string {
        const p = date.split("-").map(Number);
        return Qt.locale().dayName(new Date(p[0], p[1] - 1, p[2]).getDay(), Locale.ShortFormat);
    }

    DashText {
        anchors.centerIn: parent
        visible: !Weather.ready
        text: Weather.configured ? (Weather.error || "Weather loading…") : "Weather not configured ([weather] in config.toml)"
        color: Theme.muted
        size: 2
    }

    Column {
        anchors.fill: parent
        spacing: 14
        visible: Weather.ready

        Row {
            spacing: 18

            DashText {
                text: Weather.ready ? Weather.icon(Weather.current.code, Weather.current.isDay) : ""
                size: 40
                color: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                DashText {
                    text: Location.city || "Unknown location"
                    color: Theme.muted
                    size: 1
                }

                DashText {
                    text: Weather.ready ? Math.round(Weather.current.temp) + root.deg + "  " + Weather.describe(Weather.current.code) : ""
                    size: 12
                    font.bold: true
                }

                DashText {
                    text: Weather.ready ? "Feels " + Math.round(Weather.current.apparent) + "°  ·  Humidity " + Math.round(Weather.current.humidity) + "%  ·  Wind " + Math.round(Weather.current.wind) + (root.imperial ? " mph" : " km/h") : ""
                    color: Theme.muted
                }
            }
        }

        Card {
            width: parent.width
            height: 112
            padding: 10

            Row {
                anchors.fill: parent

                Repeater {
                    model: Weather.hourly

                    Column {
                        id: hour

                        required property var modelData

                        width: parent.width / Math.max(1, Weather.hourly.length)
                        spacing: 4

                        DashText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: hour.modelData.time.slice(11, 13)
                            color: Theme.muted
                            size: -3
                        }

                        DashText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Weather.icon(hour.modelData.code, true)
                            size: 2
                        }

                        DashText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Math.round(hour.modelData.temp) + "°"
                            size: -2
                        }

                        DashText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: hour.modelData.precipProb > 0 ? Math.round(hour.modelData.precipProb) + "%" : ""
                            color: Theme.accent
                            size: -4
                        }
                    }
                }
            }
        }

        Column {
            width: parent.width
            spacing: 2

            Repeater {
                model: Weather.daily

                Item {
                    id: dayRow

                    required property var modelData
                    required property int index

                    width: parent.width
                    height: 30

                    DashText {
                        x: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 70
                        text: dayRow.index === 0 ? "Today" : root.day(dayRow.modelData.date)
                        font.bold: dayRow.index === 0
                    }

                    DashText {
                        x: 80
                        anchors.verticalCenter: parent.verticalCenter
                        text: Weather.icon(dayRow.modelData.code, true)
                        size: 3
                    }

                    DashText {
                        x: 120
                        width: 220
                        anchors.verticalCenter: parent.verticalCenter
                        text: Weather.describe(dayRow.modelData.code)
                        color: Theme.muted
                    }

                    DashText {
                        x: 350
                        width: 60
                        anchors.verticalCenter: parent.verticalCenter
                        text: dayRow.modelData.precipProb > 0 ? Math.round(dayRow.modelData.precipProb) + "%" : ""
                        color: Theme.accent
                    }

                    DashText {
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(dayRow.modelData.min) + "° / " + Math.round(dayRow.modelData.max) + "°"
                    }
                }
            }
        }
    }
}
