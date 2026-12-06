pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Pending system (pacman + AUR via yay) and mise tool updates from
// helpers/nsh-updates, every `[bar] updatesInterval` minutes and on demand.
// `run()` opens a terminal with `[updates] command` and re-checks after it.
// nsh updates check | run | status
Singleton {
    id: root

    property var repo: []
    property var aur: []
    property var mise: []
    property var errors: []
    property bool busy: false
    readonly property int count: repo.length + aur.length + mise.length
    readonly property var command: Config.get("updates.command", ["sh", "-c", "yay -Syu; mise upgrade; printf '\\nDone. Enter closes.'; read -r _"])

    function check(): void {
        if (!proc.running) {
            busy = true;
            proc.running = true;
        }
    }

    function run(): void {
        Terminal.run(command, Config.get("updates.terminal", []));
        recheck.restart();
    }

    Timer {
        running: true
        repeat: true
        triggeredOnStart: true
        interval: Math.max(5, Config.get("bar.updatesInterval", 60)) * 60000
        onTriggered: root.check()
    }

    // A terminal run takes a while; look again a few times after it starts.
    Timer {
        id: recheck

        property int left: 0

        interval: 60000
        repeat: true
        onRunningChanged: if (running)
            left = 10
        onTriggered: {
            root.check();
            if (--left <= 0)
                stop();
        }
    }

    Process {
        id: proc

        command: [Paths.helper("nsh-updates"), "check"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.busy = false;
                try {
                    const r = JSON.parse(text);
                    root.repo = r.repo;
                    root.aur = r.aur;
                    root.mise = r.mise;
                    root.errors = r.errors;
                } catch (e) {
                    root.errors = ["nsh-updates: " + e];
                }
            }
        }
    }

    IpcHandler {
        target: "updates"

        function check(): void {
            root.check();
        }
        function run(): void {
            root.run();
        }
        function status(): string {
            return JSON.stringify({
                repo: root.repo,
                aur: root.aur,
                mise: root.mise,
                errors: root.errors
            });
        }
    }
}
