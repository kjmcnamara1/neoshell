pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// City, current conditions, the next 24 hours and 7 days, in Weather's units.
BarPopup {
    id: root

    readonly property bool imperial: Weather.units === "imperial"
    readonly property string deg: imperial ? "°F" : "°C"

    width: 560
    hints: [
        {
            action: "close",
            label: "close"
        }
    ]

    function day(date: string): string {
        const p = date.split("-").map(Number);
        return Qt.locale().dayName(new Date(p[0], p[1] - 1, p[2]).getDay(), Locale.ShortFormat);
    }

    PopupText {
        visible: !Weather.ready
        text: Weather.configured ? (Weather.error || "Weather loading…") : "Weather not configured ([weather] in config.toml)"
        color: Theme.muted
        size: 2
    }

    Column {
        width: parent.width
        spacing: 14
        visible: Weather.ready

        Row {
            spacing: 18

            PopupText {
                text: Weather.ready ? Weather.icon(Weather.current.code, Weather.current.isDay) : ""
                size: 40
                color: Weather.ready ? Weather.color(Weather.current.code, Weather.current.isDay) : Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                PopupText {
                    text: Location.city || "Unknown location"
                    color: Theme.muted
                    size: 1
                }

                PopupText {
                    text: Weather.ready ? Math.round(Weather.current.temp) + root.deg + "  " + Weather.describe(Weather.current.code) : ""
                    size: 12
                    font.bold: true
                }

                PopupText {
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

                        PopupText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: hour.modelData.time.slice(11, 13)
                            color: Theme.muted
                            size: -3
                        }

                        PopupText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Weather.icon(hour.modelData.code, true)
                            size: 2
                            color: Weather.color(hour.modelData.code, true)
                        }

                        PopupText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Math.round(hour.modelData.temp) + "°"
                            size: -2
                        }

                        PopupText {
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

                    PopupText {
                        x: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 70
                        text: dayRow.index === 0 ? "Today" : root.day(dayRow.modelData.date)
                        font.bold: dayRow.index === 0
                    }

                    PopupText {
                        x: 80
                        anchors.verticalCenter: parent.verticalCenter
                        text: Weather.icon(dayRow.modelData.code, true)
                        size: 3
                        color: Weather.color(dayRow.modelData.code, true)
                    }

                    PopupText {
                        x: 120
                        width: 220
                        anchors.verticalCenter: parent.verticalCenter
                        text: Weather.describe(dayRow.modelData.code)
                        color: Theme.muted
                    }

                    PopupText {
                        x: 350
                        width: 60
                        anchors.verticalCenter: parent.verticalCenter
                        text: dayRow.modelData.precipProb > 0 ? Math.round(dayRow.modelData.precipProb) + "%" : ""
                        color: Theme.accent
                    }

                    PopupText {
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
