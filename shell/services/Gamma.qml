pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import "gamma.js" as G

// Screen temperature via a wlsunset child process (gamma.js builds its argv).
// Mode and manual temperature persist in ShellState (`gammaMode`, `gammaTemp`);
// [gamma] holds the defaults. Every change restarts wlsunset. Without wlsunset
// (`[gamma] command`) on PATH, `mode` reads "unavailable" and nothing runs.
// nsh gamma mode <auto|manual|off> | temp <K> | toggle | status
Singleton {
    id: root

    // Config.data is {} until nsh-config answers; decide nothing before that.
    readonly property bool configReady: Config.data.modules !== undefined
    readonly property bool enabled: configReady && Config.get("modules.gamma.enabled", true)
    readonly property string command: Config.get("gamma.command", "wlsunset")
    property bool checked: false
    property bool probeAgain: false
    property bool available: false
    readonly property string chosenMode: {
        const m = ShellState.get("gammaMode", Config.get("gamma.mode", "auto"));
        return G.validMode(m) ? m : "auto";
    }
    readonly property int temp: G.clampTemp(ShellState.get("gammaTemp", Config.get("gamma.temp", 4500)))
    // What the bar shows: "unavailable" until wlsunset is found.
    readonly property string mode: !enabled ? "off" : available ? chosenMode : "unavailable"
    readonly property var argv: !enabled || !available ? [] : G.args({
        mode: chosenMode,
        temp: temp,
        dayTemp: Config.get("gamma.dayTemp", 6500),
        nightTemp: Config.get("gamma.nightTemp", 4000),
        sunrise: Config.get("gamma.sunrise", ""),
        sunset: Config.get("gamma.sunset", ""),
        transition: Config.get("gamma.transition", 1800),
        located: Location.ready,
        lat: Location.lat,
        lon: Location.lon
    })
    // Where auto mode takes sunrise/sunset from, for the bar popup.
    readonly property string autoSource: {
        const rise = Config.get("gamma.sunrise", ""), set = Config.get("gamma.sunset", "");
        if (G.validTime(rise) && G.validTime(set))
            return rise + "–" + set;
        return Location.ready ? "sun · " + (Location.city || Location.lat + ", " + Location.lon) : G.FALLBACK_SUNRISE + "–" + G.FALLBACK_SUNSET;
    }
    // Auto mode without fixed times waits briefly for the location before
    // falling back to 07:00/19:00, so startup does not run wlsunset twice.
    readonly property bool needsLocation: chosenMode === "auto" && !Location.ready && !(G.validTime(Config.get("gamma.sunrise", "")) && G.validTime(Config.get("gamma.sunset", "")))
    property bool locationGraceOver: false
    property var runningArgv: []
    property var pendingArgv: null
    // From wlsunset's own log: the temperature it last applied (0 = none yet)
    // and why the compositor refused it ("" = fine). Night light that "does
    // nothing" is usually one of: another gamma client (DMS, hyprsunset)
    // already holds the outputs, the GPU/VM has no gamma tables, or auto mode
    // in daytime (6500 K = no tint).
    property int appliedTemp: 0
    // The temperature in effect: auto mode's current value (what wlsunset
    // reports), else the manual one. Adjustments step from this.
    readonly property int current: mode === "auto" && appliedTemp > 0 ? appliedTemp : temp
    property string problem: ""

    function setMode(m: string): string {
        if (!G.validMode(m))
            return "error: unknown mode '" + m + "' (auto, manual, off)";
        ShellState.set("gammaMode", m);
        return mode;
    }

    function setTemp(k: int): string {
        ShellState.set("gammaTemp", G.clampTemp(k));
        return setMode("manual");
    }

    function toggle(): string {
        return setMode(G.toggled(chosenMode, Config.get("gamma.mode", "auto")));
    }

    function status(): string {
        return JSON.stringify({
            available: available,
            mode: mode,
            temp: temp,
            applied: appliedTemp,
            problem: problem,
            argv: runningArgv
        });
    }

    // Restart wlsunset with argv (or just stop it for []). A running process is
    // stopped first; onExited starts the pending one.
    function sync(): void {
        if (needsLocation && !locationGraceOver)
            return;
        if (!checked || !configReady || (JSON.stringify(argv) === JSON.stringify(runningArgv) && proc.running === (argv.length > 0)))
            return;
        pendingArgv = argv;
        if (proc.running)
            proc.running = false;
        else
            startPending();
    }

    function startPending(): void {
        const a = pendingArgv;
        pendingArgv = null;
        if (a === null)
            return;
        runningArgv = a;
        appliedTemp = 0;
        problem = "";
        if (a.length === 0)
            return;
        proc.command = [command].concat(a);
        proc.running = true;
    }

    onArgvChanged: syncTimer.restart()
    onEnabledChanged: recheck()
    onCommandChanged: recheck()

    // Look for the program again (after config load or a `command` change).
    function recheck(): void {
        if (!enabled)
            return;
        checked = false;
        if (probe.running)
            probeAgain = true;
        else
            probe.running = true;
    }

    Timer {
        interval: 15000
        running: true
        onTriggered: {
            root.locationGraceOver = true;
            root.sync();
        }
    }

    Timer {
        id: syncTimer

        interval: 200
        onTriggered: root.sync()
    }

    Process {
        id: probe

        command: ["sh", "-c", "command -v \"$1\"", "sh", root.command]
        stdout: StdioCollector {}
        onExited: code => {
            if (root.probeAgain) {
                root.probeAgain = false;
                running = true;
                return;
            }
            root.available = code === 0;
            if (!root.available)
                console.info("gamma:", root.command, "not found; screen temperature is unavailable");
            root.checked = true;
            root.sync();
        }
    }

    function log(line: string): void {
        const t = /setting temperature to (\d+) K/.exec(line);
        if (t)
            appliedTemp = Number(t[1]);
        else if (/gamma control of output .* failed/.test(line))
            problem = "the compositor refused gamma control (another night light such as DMS holds it, or the GPU has no gamma tables)";
        else if (/gamma_control_manager missing|doesn't support wlr-gamma-control/.test(line))
            problem = "this compositor has no wlr-gamma-control";
        else if (/could not create gamma table/.test(line))
            problem = "could not create a gamma table";
        else
            return;
        if (problem !== "" && !t)
            console.warn("gamma:", line.trim());
    }

    Process {
        id: proc

        stdout: SplitParser {
            onRead: line => root.log(line)
        }
        stderr: SplitParser {
            onRead: line => root.log(line)
        }
        onExited: (code, status) => {
            if (root.pendingArgv !== null) {
                root.startPending();
                return;
            }
            console.warn("gamma: wlsunset exited (" + code + ")");
            if (root.problem === "")
                root.problem = "wlsunset exited (" + code + ")";
            root.runningArgv = [];
        }
    }

    IpcHandler {
        target: "gamma"

        function mode(m: string): string {
            return root.setMode(m);
        }

        function temp(k: int): string {
            return root.setTemp(k);
        }

        function toggle(): string {
            return root.toggle();
        }

        function status(): string {
            return root.status();
        }
    }
}
