pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme
import "../../../services/weather.js" as W

// Weather in the DMS layout: current conditions at a glance (top left), the
// details (top right), then the next 8 hours and 7 days as horizontal strips
// over smoothed temperature curves. Units follow [weather] units.
BarPopup {
    id: root

    readonly property bool imperial: Weather.units === "imperial"
    readonly property string deg: imperial ? "°F" : "°C"
    readonly property var c: Weather.current
    readonly property var today: Weather.daily.length > 0 ? Weather.daily[0] : null

    function day(date: string): string {
        const p = date.split("-").map(Number);
        const d = new Date(p[0], p[1] - 1, p[2]);
        return date === (today ? today.date : "") ? "Today" : Qt.locale().dayName(d.getDay(), Locale.ShortFormat);
    }

    function clock(iso: string): string {
        return iso.length >= 16 ? iso.slice(11, 16) : "—";
    }

    function fmt(v: real, unit: string, digits: int): string {
        return isNaN(v) ? "—" : v.toFixed(digits) + unit;
    }

    width: Theme.s(640)
    spacing: Theme.s(14)
    hints: [
        {
            action: "close",
            label: "close"
        }
    ]

    PopupText {
        visible: !Weather.ready
        text: Weather.configured ? (Weather.error || "Weather loading…") : "Weather not configured ([weather] in config.toml)"
        color: Theme.muted
    }

    Item {
        visible: Weather.ready
        width: root.width
        height: Math.max(now.implicitHeight, details.implicitHeight)

        // at a glance
        Row {
            id: now

            spacing: Theme.s(14)

            PopupText {
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.ready ? Weather.icon(root.c.code, root.c.isDay) : ""
                color: Weather.ready ? Weather.color(root.c.code, root.c.isDay) : Theme.fg
                size: 34
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter

                PopupText {
                    text: Weather.ready ? Math.round(root.c.temp) + root.deg : ""
                    size: 20
                    font.bold: true
                }

                PopupText {
                    text: Weather.ready ? Weather.describe(root.c.code) : ""
                }

                PopupText {
                    text: (Location.city || "Unknown location") + (root.today ? "  ·  ↑" + Math.round(root.today.max) + "° ↓" + Math.round(root.today.min) + "°" : "")
                    color: Theme.muted
                    size: -1
                }
            }
        }

        // details
        Grid {
            id: details

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            columns: 2
            columnSpacing: Theme.s(14)
            rowSpacing: Theme.s(3)

            Repeater {
                model: Weather.ready ? [["Feels like", Math.round(root.c.apparent) + "°"], ["Humidity", root.fmt(root.c.humidity, "%", 0)], ["Wind", root.fmt(root.c.wind, root.imperial ? " mph" : " km/h", 0) + " " + W.compass(root.c.windDir)], ["Pressure", root.fmt(root.c.pressure, " hPa", 0)], ["UV index", root.fmt(root.c.uv, "", 1)], ["Clouds", root.fmt(root.c.cloud, "%", 0)], ["Visibility", isNaN(root.c.visibility) ? "—" : root.imperial ? (root.c.visibility / 5280).toFixed(1) + " mi" : (root.c.visibility / 1000).toFixed(1) + " km"], ["Sunrise · set", root.today ? root.clock(root.today.sunrise) + " · " + root.clock(root.today.sunset) : "—"]].reduce((a, kv) => a.concat(kv), []) : []

                PopupText {
                    required property string modelData
                    required property int index

                    horizontalAlignment: index % 2 === 0 ? Text.AlignLeft : Text.AlignRight
                    text: modelData
                    color: index % 2 === 0 ? Theme.muted : Theme.fg
                    size: -1
                }
            }
        }
    }

    PopupSection {
        visible: Weather.ready
        text: "NEXT 8 HOURS"
    }

    ForecastStrip {
        visible: Weather.ready
        width: root.width
        items: Weather.hourly.slice(0, 8)
        label: it => it.time.slice(11, 16)
        high: it => it.temp
        isDay: it => it.isDay
    }

    PopupSection {
        visible: Weather.ready
        text: "7 DAYS"
    }

    ForecastStrip {
        visible: Weather.ready
        width: root.width
        items: Weather.daily
        label: it => root.day(it.date)
        high: it => it.max
        low: it => it.min
    }
}
