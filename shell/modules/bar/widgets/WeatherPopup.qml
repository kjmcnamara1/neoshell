pragma ComponentBehavior: Bound

import QtQuick
import qs.components
import qs.services
import qs.theme
import "../../../services/weather.js" as W

// Weather in the DMS layout: current conditions at a glance (top left), the
// details (top right), then the next 8 hours and 7 days as horizontal strips
// over smoothed temperature curves. Units follow [weather] units.
// `/` (or clicking the place name) searches for another place: type, j/k,
// Enter uses it for weather and the bar clock; the first row goes back to
// automatic location. Esc leaves the search.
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

    property bool searching: false
    readonly property var places: Location.pick ? [null].concat(Location.results) : Location.results

    function openSearch(): void {
        searching = true;
        nav.mode = "insert";
        placeField.text = "";
        placeField.forceActiveFocus();
    }

    function key(name: string, count: int): bool {
        if (name === "insert") {
            openSearch();
            return true;
        }
        return false;
    }

    function activate(i: int): void {
        if (!searching || i < 0 || i >= places.length)
            return;
        Location.choose(places[i]);
        searching = false;
        nav.mode = "normal";
    }

    width: Theme.s(640)
    count: searching ? places.length : 0
    hasInput: searching
    spacing: Theme.s(14)
    hints: [
        {
            action: "insert",
            label: "change place"
        },
        {
            action: "close",
            label: "close"
        }
    ]

    Connections {
        target: root.nav

        function onModeChanged(): void {
            if (root.nav.mode === "normal" && root.places.length === 0)
                root.searching = false;
        }
    }

    Timer {
        id: searchDelay

        interval: 350
        onTriggered: Location.search(placeField.text)
    }

    // Place search: field + results (replaces the forecast while open).
    Column {
        visible: root.searching
        width: root.width
        spacing: 4

        Rectangle {
            width: parent.width
            height: Theme.s(34)
            radius: height / 2
            color: Qt.alpha(Theme.bg, 0.45)
            border.width: 1
            border.color: placeField.activeFocus ? Theme.primary : Qt.alpha(Theme.fg, 0.12)

            VimTextField {
                id: placeField

                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                verticalAlignment: TextInput.AlignVCenter
                nav: root.nav
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                onTextChanged: {
                    root.current = 0;
                    searchDelay.restart();
                }

                PopupText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: placeField.text === ""
                    text: "City (\"Paris\", \"Portland, Maine\")"
                    color: Theme.muted
                }
            }
        }

        Repeater {
            model: root.places

            PopupRow {
                required property var modelData
                required property int index

                glyph: String.fromCodePoint(modelData ? 0xF034E : 0xF1A52) // map-marker / crosshairs-gps
                label: modelData ? modelData.label : "Automatic (this machine's location)"
                detail: modelData ? modelData.timezone : ""
                selected: root.current === index
                onClicked: root.activate(index)
            }
        }

        PopupText {
            visible: Location.searching || Location.searchError !== ""
            text: Location.searching ? "Searching…" : Location.searchError
            color: Theme.muted
            size: -1
        }
    }

    PopupText {
        visible: !Weather.ready
        text: Weather.configured ? (Weather.error || "Weather loading…") : "Weather not configured ([weather] in config.toml)"
        color: Theme.muted
    }

    Row {
        visible: Weather.ready && !root.searching
        width: root.width
        height: Math.max(now.implicitHeight, details.implicitHeight)

        // at a glance
        Item {
            width: parent.width / 2
            height: parent.height

            Row {
                id: now

                anchors.centerIn: parent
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
                        visible: root.today !== null
                        text: root.today ? "↑" + Math.round(root.today.max) + "°  ↓" + Math.round(root.today.min) + "°" : ""
                        color: Theme.muted
                        size: -1
                    }
                }
            }
        }

        // details: two columns of KEY over value
        Item {
            width: parent.width / 2
            height: parent.height

            Column {
                id: details

                anchors.centerIn: parent
                spacing: Theme.s(10)

                // Place name; click (or /) to change it.
                PopupText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "\u{F034E} " + (Location.city || "Unknown location")
                    color: cityMouse.containsMouse ? Theme.primary : Theme.fg
                    font.bold: true
                    size: 4

                    MouseArea {
                        id: cityMouse

                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openSearch()
                    }
                }

                Grid {
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: 2
                    columnSpacing: Theme.s(12)
                    rowSpacing: Theme.s(8)

                    Repeater {
                        model: Weather.ready ? [["Feels", Math.round(root.c.apparent) + "°"], ["Humid", root.fmt(root.c.humidity, "%", 0)], ["Wind", root.fmt(root.c.wind, root.imperial ? " mph" : " km/h", 0) + " " + W.compass(root.c.windDir)], ["Pressure", root.fmt(root.c.pressure, " hPa", 0)], ["UV index", root.fmt(root.c.uv, "", 1)], ["Clouds", root.fmt(root.c.cloud, "%", 0)], ["Vis", isNaN(root.c.visibility) ? "—" : root.imperial ? (root.c.visibility / 5280).toFixed(1) + " mi" : (root.c.visibility / 1000).toFixed(1) + " km"], ["Sun", root.today ? root.clock(root.today.sunrise) + " · " + root.clock(root.today.sunset) : "—"]] : []

                        Column {
                            id: cell

                            required property var modelData

                            width: Theme.s(124)

                            PopupText {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: cell.modelData[0].toUpperCase()
                                color: Theme.muted
                                font.bold: true
                                size: -3
                            }

                            PopupText {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: cell.modelData[1]
                            }
                        }
                    }
                }
            }
        }
    }

    PopupSection {
        visible: Weather.ready && !root.searching
        text: "NEXT 8 HOURS"
    }

    ForecastStrip {
        visible: Weather.ready && !root.searching
        width: root.width
        items: Weather.hourly.slice(0, 8)
        label: it => it.time.slice(11, 16)
        high: it => it.temp
        isDay: it => it.isDay
    }

    PopupSection {
        visible: Weather.ready && !root.searching
        text: "7 DAYS"
    }

    ForecastStrip {
        visible: Weather.ready && !root.searching
        width: root.width
        items: Weather.daily
        label: it => root.day(it.date)
        high: it => it.max
        low: it => it.min
    }
}
