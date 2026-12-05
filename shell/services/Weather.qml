pragma ComponentBehavior: Bound
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import "weather.js" as W

// Open-Meteo forecast for Location, every [weather] interval minutes and when
// the location moves; exponential backoff on errors. The last good response is
// cached in <state>/weather.json and shown at start, so it works offline.
// nsh weather get|refresh
Singleton {
    id: root

    property bool ready: false
    property string error: ""
    readonly property string units: Config.get("weather.units", "metric") === "imperial" ? "imperial" : "metric"
    property var current: ({}) // { temp, apparent, code, isDay, wind, humidity }
    property var hourly: [] // 24 × { time, temp, code, precipProb }
    property var daily: [] // 7 × { date, min, max, code, precipProb }
    property real updatedAt: 0 // epoch ms of the data shown
    // The forecast place's offset from UTC in seconds (timezone=auto), or null.
    property var utcOffset: null

    readonly property bool configured: Config.get("weather", null) !== null
    readonly property int intervalMs: Math.max(1, Config.get("weather.interval", 15)) * 60000
    readonly property bool canFetch: configured && Location.ready
    property bool busy: false
    property bool queued: false
    property int failures: 0
    property bool cacheApplied: false

    function refresh(): void {
        if (!canFetch)
            return;
        if (busy) {
            queued = true;
            return;
        }
        busy = true;
        request.createObject(root, {
            units: units,
            lat: Location.lat,
            lon: Location.lon
        });
    }

    // Data fetched for other units or another place is not shown as current.
    function icon(code: int, isDay: bool): string {
        return W.icon(code, isDay);
    }

    function describe(code: int): string {
        return W.describe(code);
    }

    readonly property var tones: ({
            sun: "#F6C177",
            moon: "#C4B5FD",
            cloud: "#AEB7C7",
            fog: "#9AA3B2",
            rain: "#7AB8F5",
            snow: "#E6F0FF",
            storm: "#C792EA"
        })

    function color(code: int, isDay: bool): color {
        return tones[W.tone(code, isDay)];
    }

    function show(text: string, units: string, lat: real, lon: real, at: real): bool {
        if (units !== root.units || lat !== Location.lat || lon !== Location.lon)
            return false;
        const r = W.parseForecast(text);
        if (r.error)
            return false;
        current = r.current;
        hourly = r.hourly;
        daily = r.daily;
        utcOffset = r.utcOffset;
        updatedAt = at;
        ready = true;
        return true;
    }

    function finish(text: string, units: string, lat: real, lon: real): void {
        busy = false;
        const r = W.parseForecast(text);
        if (r.error) {
            failures++;
            error = r.error;
            timer.interval = W.backoff(failures, 30000, 1800000);
            console.warn("weather: fetch failed (" + r.error + "), retrying in", timer.interval / 1000, "s");
        } else {
            failures = 0;
            error = "";
            const at = Date.now();
            show(text, units, lat, lon, at);
            cache.setText(JSON.stringify({
                units: units,
                lat: lat,
                lon: lon,
                updatedAt: at,
                response: text
            }) + "\n");
            timer.interval = intervalMs;
        }
        timer.restart();
        if (queued) {
            queued = false;
            refresh();
        }
    }

    // First time location and config are known: show the cache, and fetch
    // unless the cache is younger than the interval.
    function start(): void {
        cacheApplied = true;
        let c = null;
        try {
            c = JSON.parse(cache.text() || "null");
        } catch (e) {
            c = null;
        }
        if (c && show(c.response, c.units, c.lat, c.lon, c.updatedAt) && Date.now() - c.updatedAt < intervalMs) {
            timer.interval = intervalMs - (Date.now() - c.updatedAt);
            timer.restart();
            return;
        }
        refresh();
    }

    function toJson(): string {
        return JSON.stringify({
            ready: ready,
            units: units,
            current: current,
            city: Location.city,
            updatedAt: updatedAt
        });
    }

    onCanFetchChanged: if (canFetch && !cacheApplied)
        start()
    onUnitsChanged: if (cacheApplied)
        Qt.callLater(refresh)
    onIntervalMsChanged: if (cacheApplied && failures === 0)
        Qt.callLater(refresh)

    Connections {
        target: Location

        function onLatChanged(): void {
            if (root.cacheApplied)
                Qt.callLater(root.refresh);
        }
        function onLonChanged(): void {
            if (root.cacheApplied)
                Qt.callLater(root.refresh);
        }
    }

    FileView {
        id: cache

        path: Paths.stateDir + "/weather.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
    }

    Timer {
        id: timer

        onTriggered: root.refresh()
    }

    Component {
        id: request

        Process {
            id: proc

            required property string units
            required property real lat
            required property real lon

            running: true
            // No -f: Open-Meteo explains a bad request in a JSON { reason }.
            command: ["curl", "-sS", "--max-time", "10", W.forecastUrl(lat, lon, units)]
            stdout: StdioCollector {
                onStreamFinished: {
                    root.finish(this.text, proc.units, proc.lat, proc.lon);
                    proc.destroy();
                }
            }
        }
    }

    IpcHandler {
        target: "weather"

        function refresh(): void {
            root.refresh();
        }
        function get(): string {
            return root.toJson();
        }
    }
}
