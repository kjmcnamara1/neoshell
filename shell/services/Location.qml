pragma ComponentBehavior: Bound
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import "weather.js" as W

// Where the user is, for weather (and later gamma). [location] mode = "manual"
// uses lat/lon from config. "auto" starts from the cached fix in
// <state>/location.json, then asks an IP geolocation provider (falling back to
// ip-api.com) and repeats every 6 h. Coordinates are rounded to 2 decimals.
// nsh location get|refresh
Singleton {
    id: root

    property bool ready: false
    property real lat: 0
    property real lon: 0
    property string city: ""
    property string source: "" // "config" | "ip" | "cache" | ""

    // Config.data is empty until nsh-config has run once.
    readonly property bool configured: Config.get("location", null) !== null
    readonly property bool manual: Config.get("location.mode", "auto") === "manual"
    readonly property real configLat: Config.get("location.lat", 0)
    readonly property real configLon: Config.get("location.lon", 0)
    readonly property string provider: Config.get("location.provider", "https://ipapi.co/json/")
    readonly property string fallback: "http://ip-api.com/json/"
    readonly property int refreshMs: 6 * 3600 * 1000
    property bool busy: false
    property int failures: 0

    function set(lat: real, lon: real, city: string, source: string): void {
        root.lat = W.round2(lat);
        root.lon = W.round2(lon);
        root.city = city;
        root.source = source;
        ready = true;
    }

    function apply(): void {
        if (!configured)
            return;
        const mode = Config.get("location.mode", "auto");
        if (mode !== "auto" && mode !== "manual")
            console.warn("location: unknown mode '" + mode + "', using auto");
        if (manual) {
            timer.stop();
            set(configLat, configLon, "", "config");
            return;
        }
        if (source === "" || source === "config")
            loadCache();
        refresh();
    }

    function loadCache(): void {
        const c = W.parseLocation(cache.text());
        if (!c.error)
            set(c.lat, c.lon, c.city, "cache");
    }

    function refresh(): void {
        if (!configured || manual || busy)
            return;
        busy = true;
        const urls = provider === fallback ? [provider] : [provider, fallback];
        request.createObject(root, {
            urls: urls
        });
    }

    function finish(urls: var, text: string): void {
        const r = W.parseLocation(text);
        if (r.error && urls.length > 1) {
            console.info("location:", urls[0], "failed (" + r.error + "), trying", urls[1]);
            request.createObject(root, {
                urls: urls.slice(1)
            });
            return;
        }
        busy = false;
        if (manual)
            return;
        if (r.error) {
            failures++;
            timer.interval = W.backoff(failures, 60000, 1800000);
            console.warn("location: lookup failed (" + r.error + "), retrying in", timer.interval / 1000, "s");
        } else {
            failures = 0;
            set(r.lat, r.lon, r.city, "ip");
            cache.setText(JSON.stringify({
                lat: r.lat,
                lon: r.lon,
                city: r.city,
                fetchedAt: Date.now()
            }) + "\n");
            timer.interval = refreshMs;
        }
        timer.restart();
    }

    function toJson(): string {
        return JSON.stringify({
            ready: ready,
            lat: lat,
            lon: lon,
            city: city,
            source: source
        });
    }

    onConfiguredChanged: apply()
    onManualChanged: apply()
    onConfigLatChanged: if (manual)
        apply()
    onConfigLonChanged: if (manual)
        apply()
    onProviderChanged: refresh()

    FileView {
        id: cache

        path: Paths.stateDir + "/location.json"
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

            required property var urls

            running: true
            // -f: an HTTP error is a failure (empty stdout), not a JSON body to parse.
            command: ["curl", "-fsS", "--max-time", "5", urls[0]]
            stdout: StdioCollector {
                onStreamFinished: {
                    root.finish(proc.urls, this.text);
                    proc.destroy();
                }
            }
        }
    }

    IpcHandler {
        target: "location"

        function get(): string {
            return root.toJson();
        }
        function refresh(): void {
            root.refresh();
        }
    }
}
