pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.components
import qs.services
import qs.theme
import "../../../services/weather.js" as W

// Weather in the DMS layout: current conditions at a glance (top left), the
// details (top right), then 8 hours and 7 days as horizontal strips over
// smoothed temperature curves. Units follow [weather] units.
// Keys: j/k pick a row (place name, details ×2, hourly, daily), h/l a cell,
// Enter copies it (on the place name it opens the place search); H/L move the selected forecast (both when none) later/earlier in time
// (the current hour/day keeps a faint outline); t resets. Click selects too,
// the wheel over a strip moves it.
// The place search (Enter on the place name, `/`, or clicking it) takes a city
// or ZIP: type, j/k, Enter uses it for weather, the bar clock and the screen
// temperature's sun times; the first row goes back to automatic location. Esc
// leaves the search.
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

    // Selection: "" | "d0" | "d1" (detail rows) | "hourly" | "daily", and a column.
    property string selSec: ""
    property int selCol: 0
    property int hourOff: 0
    property int dayOff: 0
    property string copied: ""
    readonly property var rowsOrder: ["place", "d0", "d1", "hourly", "daily"]
    readonly property var hourItems: Weather.hourly.slice(hourOff, hourOff + 8)
    readonly property var dayItems: Weather.daily.slice(dayOff, dayOff + 7)
    readonly property var detailItems: Weather.ready ? [["Feels", Math.round(c.apparent) + "°"], ["Wind", fmt(c.wind, imperial ? " mph" : " km/h", 0) + " " + W.compass(c.windDir)], ["UV", fmt(c.uv, "", 1)], ["Clouds", fmt(c.cloud, "%", 0)], ["Humid", fmt(c.humidity, "%", 0)], ["Press", fmt(c.pressure, " hPa", 0)], ["Vis", isNaN(c.visibility) ? "—" : imperial ? (c.visibility / 5280).toFixed(1) + " mi" : (c.visibility / 1000).toFixed(1) + " km"], ["Sun", today ? clock(today.sunrise) + "–" + clock(today.sunset) : "—"]] : []

    function colsOf(sec: string): int {
        return sec === "place" ? 1 : sec === "hourly" ? hourItems.length : sec === "daily" ? dayItems.length : 4;
    }

    function moveRow(d: int): void {
        const i = rowsOrder.indexOf(selSec);
        selSec = rowsOrder[i < 0 ? (d > 0 ? 0 : rowsOrder.length - 1) : Math.max(0, Math.min(rowsOrder.length - 1, i + d))];
        selCol = Math.min(selCol, colsOf(selSec) - 1);
    }

    function shift(sec: string, d: int): void {
        if (sec === "hourly")
            hourOff = Math.max(0, Math.min(Math.max(0, Weather.hourly.length - 8), hourOff + d));
        else if (sec === "daily")
            dayOff = Math.max(0, Math.min(Math.max(0, Weather.daily.length - 7), dayOff + d));
    }

    // h/l; in a forecast row, stepping past an edge scrolls it.
    function moveCol(d: int): void {
        if (selSec === "")
            moveRow(1);
        const n = colsOf(selSec), next = selCol + d;
        if ((selSec === "hourly" || selSec === "daily") && (next < 0 || next >= n))
            shift(selSec, next < 0 ? next : next - n + 1);
        selCol = Math.max(0, Math.min(n - 1, next));
    }

    function reset(): void {
        selSec = "";
        selCol = 0;
        hourOff = 0;
        dayOff = 0;
    }

    function selectedText(): string {
        if (selSec === "d0" || selSec === "d1") {
            const d = detailItems[(selSec === "d1" ? 4 : 0) + selCol];
            return d ? d[0] + ": " + d[1] : "";
        }
        const it = selSec === "hourly" ? hourItems[selCol] : selSec === "daily" ? dayItems[selCol] : null;
        if (!it)
            return "";
        const rain = it.precipProb > 0 ? ", rain " + it.precipProb + "%" : "";
        const m = selSec === "daily" ? W.moonPhase(it.date) : null;
        const moon = m ? ", " + m.name : "";
        return selSec === "hourly" ? day(it.time.slice(0, 10)) + " " + it.time.slice(11, 16) + ": " + Math.round(it.temp) + deg + ", " + Weather.describe(it.code) + rain : day(it.date) + " " + it.date + ": " + Math.round(it.max) + "° / " + Math.round(it.min) + deg + ", " + Weather.describe(it.code) + rain + moon;
    }

    function copySelected(): void {
        const t = selectedText();
        if (t === "")
            return;
        Quickshell.clipboardText = t;
        copied = "Copied: " + t;
        copiedTimer.restart();
    }

    function key(name: string, count: int): bool {
        if (name === "insert") {
            openSearch();
            return true;
        }
        if (searching)
            return false;
        if (name === "down" || name === "up")
            moveRow(name === "down" ? count : -count);
        else if (name === "left" || name === "right")
            moveCol(name === "right" ? count : -count);
        else if (name === "first" || name === "last") {
            if (selSec === "")
                moveRow(1);
            selCol = name === "first" ? 0 : colsOf(selSec) - 1;
        } else if (name === "prev_page" || name === "next_page") {
            const d = name === "next_page" ? count : -count;
            for (const sec of (selSec === "hourly" || selSec === "daily" ? [selSec] : ["hourly", "daily"]))
                shift(sec, d);
        } else if (name === "today")
            reset();
        else if (name === "activate")
            selSec === "place" ? openSearch() : copySelected();
        else
            return false;
        return true;
    }

    function activate(i: int): void {
        if (!searching || i < 0 || i >= places.length)
            return;
        Location.choose(places[i]);
        searching = false;
        nav.mode = "normal";
    }

    width: Theme.s(620)
    count: searching ? places.length : 0
    hasInput: searching
    spacing: Theme.s(14)
    hints: [
        {
            action: "activate",
            label: selSec === "place" ? "change place" : "copy"
        },
        {
            action: "next_page",
            label: "later"
        },
        {
            action: "prev_page",
            label: "earlier"
        },
        {
            action: "today",
            label: "reset"
        },
        {
            action: "insert",
            label: "change place"
        },
        {
            action: "close",
            label: "close"
        }
    ].filter(h => !(h.action === "insert" && selSec === "place"))

    Connections {
        target: root.nav

        function onModeChanged(): void {
            if (root.nav.mode === "normal" && root.places.length === 0)
                root.searching = false;
        }
    }

    Timer {
        id: copiedTimer

        interval: 2500
        onTriggered: root.copied = ""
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
                    text: "City or ZIP (\"Paris\", \"Portland, Maine\", \"32202\")"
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
            width: parent.width * 0.4
            height: parent.height

            Row {
                id: now

                anchors.centerIn: parent
                spacing: Theme.s(14)

                WeatherIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Weather.ready
                    code: Weather.ready ? root.c.code : 0
                    isDay: Weather.ready ? root.c.isDay : true
                    size: Theme.s(76)
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter

                    PopupText {
                        text: Weather.ready ? Math.round(root.c.temp) + root.deg : ""
                        size: 40
                        font.bold: true
                    }

                    PopupText {
                        text: Weather.ready ? Weather.describe(root.c.code) : ""
                        size: 4
                    }

                    PopupText {
                        visible: root.today !== null
                        text: root.today ? "↑" + Math.round(root.today.max) + "°  ↓" + Math.round(root.today.min) + "°" : ""
                        color: Theme.muted
                        size: 2
                    }
                }
            }
        }

        // details: four columns of KEY over value
        Item {
            width: parent.width * 0.6
            height: parent.height

            Column {
                id: details

                anchors.centerIn: parent
                spacing: Theme.s(10)

                // Place name; click (or /) to change it.
                PopupText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "\u{F034E} " + (Location.city || "Unknown location").toUpperCase()
                    color: cityMouse.containsMouse || root.selSec === "place" ? Theme.primary : Theme.fg
                    font.bold: true
                    font.letterSpacing: 1
                    font.underline: root.selSec === "place"
                    size: 6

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
                    columns: 4
                    columnSpacing: Theme.s(4)
                    rowSpacing: Theme.s(6)

                    Repeater {
                        model: root.detailItems

                        Rectangle {
                            id: cell

                            required property var modelData
                            required property int index
                            readonly property bool isSel: root.selSec === (index < 4 ? "d0" : "d1") && root.selCol === index % 4

                            width: Theme.s(96)
                            height: cellCol.implicitHeight + Theme.s(8)
                            radius: 8
                            color: isSel ? Qt.alpha(Theme.primary, 0.2) : cellMouse.containsMouse ? Qt.alpha(Theme.primary, 0.1) : "transparent"

                            Column {
                                id: cellCol

                                anchors.centerIn: parent
                                width: parent.width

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

                            MouseArea {
                                id: cellMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.selSec = cell.index < 4 ? "d0" : "d1";
                                    root.selCol = cell.index % 4;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    PopupSection {
        visible: Weather.ready && !root.searching
        text: "\u{F0150}  Hourly"
    }

    ForecastStrip {
        visible: Weather.ready && !root.searching
        width: root.width
        items: root.hourItems
        label: it => it === Weather.hourly[0] ? "Now" : it.time.slice(11, 16)
        high: it => it.temp
        isDay: it => it.isDay
        nowIndex: -root.hourOff
        selected: root.selSec === "hourly" ? root.selCol : -1
        onPicked: i => {
            root.selSec = "hourly";
            root.selCol = i;
        }
        onShifted: d => root.shift("hourly", d)
    }

    PopupSection {
        visible: Weather.ready && !root.searching
        text: "\u{F00ED}  Daily"
    }

    ForecastStrip {
        visible: Weather.ready && !root.searching
        width: root.width
        items: root.dayItems
        label: it => root.day(it.date)
        high: it => it.max
        low: it => it.min
        moon: it => {
            const m = W.moonPhase(it.date);
            return m ? m.glyph : "";
        }
        nowIndex: -root.dayOff
        selected: root.selSec === "daily" ? root.selCol : -1
        onPicked: i => {
            root.selSec = "daily";
            root.selCol = i;
        }
        onShifted: d => root.shift("daily", d)
    }

    PopupText {
        visible: root.copied !== ""
        width: root.width
        elide: Text.ElideRight
        text: root.copied
        color: Theme.muted
        size: -1
    }
}
