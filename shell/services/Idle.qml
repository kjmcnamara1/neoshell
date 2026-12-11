pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.config
import "idle.js" as I

// Idle stages dim → lock → dpms → suspend from `[idle]` (services/idle.js),
// one IdleMonitor per stage (respectInhibitors: Wayland idle-inhibit, e.g. video).
// Our own inhibitors switch the monitors off: the manual toggle (state
// `idleInhibit`, shared with the bar widget), a playing MPRIS player, and
// windows matching `[idle] inhibitApps`. Everything is off unless
// `[modules.idle] enabled`. NEOSHELL_AUTH_MOCK=1 logs dpms/suspend instead.
Singleton {
    id: root

    readonly property bool enabled: Config.get("modules.idle.enabled", false) === true
    readonly property bool mock: Quickshell.env("NEOSHELL_AUTH_MOCK") === "1"
    readonly property var sched: I.schedule(Config.get("idle", ({})))
    readonly property bool manual: ShellState.get("idleInhibit", false) === true
    readonly property bool playing: (Mpris.players.values || []).some(p => p.isPlaying) // qmllint disable missing-property
    readonly property string inhibitReason: I.inhibitReason({
        manual: manual,
        inhibitMedia: Config.get("idle.inhibitMedia", true),
        playing: playing,
        apps: Config.get("idle.inhibitApps", []),
        windows: Compositor.state.windows
    })
    readonly property bool watching: enabled && inhibitReason === ""
    property int stage: -1
    readonly property string stageName: stage < 0 || stage >= sched.length ? "active" : sched[stage].name
    // 0..1 dim progress for the overlay; `dimSeconds` is the fade length.
    property bool dimmed: false
    readonly property int dimSeconds: sched.length > 1 && sched[0].name === "dim" ? sched[1].at - sched[0].at : 0

    signal lockRequested

    function setStage(next: int): void {
        if (next === stage)
            return;
        const acts = I.actions(sched, stage, next);
        stage = next;
        for (const a of acts)
            run(a);
    }

    function run(action: string): void {
        console.info("neoshell idle: " + action);
        if (action === "dim")
            dimmed = true;
        else if (action === "undim")
            dimmed = false;
        else if (action === "lock")
            lockRequested();
        else if (action === "dpms")
            exec(Compositor.monitorsOffArgv());
        else if (action === "wake") {
            const argv = Compositor.monitorsOnArgv();
            if (argv)
                exec(argv);
        } else if (action === "suspend")
            exec(["systemctl", "suspend"]);
    }

    function exec(argv: var): void {
        if (mock)
            console.info("neoshell idle (mock): would run " + JSON.stringify(argv));
        else
            Quickshell.execDetached(argv);
    }

    function recompute(): void {
        const idle = monitors.instances.map(m => m.isIdle);
        setStage(watching ? I.current(sched, idle) : -1);
    }

    onWatchingChanged: recompute()
    onSchedChanged: {
        stage = -1;
        dimmed = false;
    }

    Variants {
        id: monitors

        model: root.sched

        IdleMonitor {
            required property var modelData

            enabled: root.watching
            timeout: modelData.at
            respectInhibitors: true
            onIsIdleChanged: Qt.callLater(root.recompute)
        }
    }

    IpcHandler {
        target: "idle"

        function inhibit(on: bool): void {
            ShellState.set("idleInhibit", on ? true : null);
        }
        function toggleInhibit(): void {
            inhibit(!root.manual);
        }
        function status(): string {
            return I.status(root.sched, root.stage, root.inhibitReason, root.enabled);
        }
    }
}
