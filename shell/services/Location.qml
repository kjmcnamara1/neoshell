pragma ComponentBehavior: Bound
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import "weather.js" as W

// Where the user is, for weather, night light and the bar clock. A place
// picked by hand (weather popup search, `nsh location set <name>`; ShellState
// `locationPick`) wins until `nsh location auto`. Otherwise [location] mode =
// "manual" uses lat/lon from config, and "auto" starts from the cached fix in
// <state>/location.json, then asks an IP geolocation provider (falling back to
// ip-api.com) and repeats every 6 h. Coordinates are rounded to 2 decimals.
// nsh location get | refresh | set <place> | auto
Singleton {
    id: root

    property bool ready: false
    property real lat: 0
    property real lon: 0
    property string city: ""
    property string source: "" // "picked" | "config" | "ip" | "cache" | ""
    readonly property var pick: ShellState.get("locationPick", null)
    // Place search results [{name, label, lat, lon, timezone}] (search()).
    property var results: []
    property bool searching: false
    property string searchError: ""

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
        if (pick) {
            timer.stop();
            set(pick.lat, pick.lon, pick.city, "picked");
            return;
        }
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
        if (source === "" || source === "config" || source === "picked")
            loadCache();
        refresh();
    }

    function loadCache(): void {
        const c = W.parseLocation(cache.text());
        if (!c.error)
            set(c.lat, c.lon, c.city, "cache");
    }

    // Use this place until cleared (null = back to config / auto).
    function choose(place: var): void {
        ShellState.set("locationPick", place ? {
            lat: W.round2(place.lat),
            lon: W.round2(place.lon),
            city: place.name || place.city || ""
        } : null);
    }

    function search(query: string): void {
        searchError = "";
        if (query.trim() === "") {
            results = [];
            return;
        }
        searching = true;
        geocode.command = ["curl", "-fsS", "--max-time", "6", W.geocodeUrl(query)];
        geocode.running = true;
    }

    function refresh(): void {
        if (pick) {
            apply();
            return;
        }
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
        if (manual || pick)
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

    onPickChanged: apply()

    // One search at a time; a newer query restarts it.
    Process {
        id: geocode

        property var then: null

        stdout: StdioCollector {
            onStreamFinished: {
                root.searching = false;
                const r = W.parseGeocode(text);
                if (r.error) {
                    root.searchError = r.error;
                    root.results = [];
                } else {
                    root.searchError = r.length === 0 ? "no place found" : "";
                    root.results = r;
                }
                if (geocode.then) {
                    const t = geocode.then;
                    geocode.then = null;
                    t(root.results);
                }
            }
        }
        onExited: code => {
            if (code !== 0) {
                root.searching = false;
                root.searchError = "search failed (offline?)";
            }
        }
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
        // Search and take the first match (a city name, optionally ", country").
        function set(place: string): string {
            geocode.then = list => {
                if (list.length > 0)
                    root.choose(list[0]);
                else
                    console.warn("location: no place matches", place);
            };
            root.search(place);
            return "searching " + place;
        }
        // Forget the picked place.
        function auto(): void {
            root.choose(null);
        }
    }
}
