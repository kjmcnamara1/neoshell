pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Pending system (pacman + AUR via yay) and mise tool updates from
// helpers/nsh-updates, every `[bar] updatesInterval` minutes and on demand.
// `run()` opens a terminal with `[updates] command`; the terminal triggers a
// re-check as soon as the command exits.
// nsh updates check | run | status | info <repo|aur|mise> <name> | closeInfo
Singleton {
    id: root

    property var repo: []
    property var aur: []
    property var mise: []
    property var errors: []
    property bool busy: false
    readonly property int count: repo.length + aur.length + mise.length
    readonly property var command: Config.get("updates.command", ["sh", "-c", "cd && yay -Syu --noconfirm && MISE_YES=1 exec mise upgrade"])
    readonly property var commands: ({
            all: command,
            repo: Config.get("updates.commandRepo", ["sudo", "pacman", "-Syu"]),
            aur: Config.get("updates.commandAur", ["yay", "-Sua"]),
            mise: Config.get("updates.commandMise", ["env", "MISE_YES=1", "mise", "upgrade"])
        })

    // Runs `command`, then asks this shell to re-check (bin/nsh updates check),
    // then shows a green DONE / red FAILED banner and waits for Enter.
    readonly property string wrapper: 'nsh=$1; shift; "$@"; s=$?; NEOSHELL_SHELL="$NSH_QML" "$nsh" updates check >/dev/null 2>&1; ' + "if [ $s = 0 ]; then printf '\\n\\033[1;30;42m  DONE  \\033[0m \\033[1;32mSystem update finished.\\033[0m Enter closes.'; " + "else printf '\\n\\033[1;97;41m  FAILED  \\033[0m \\033[1;31mExit %s.\\033[0m Enter closes.' $s; fi; read -r _"

    function check(): void {
        if (!proc.running) {
            busy = true;
            proc.running = true;
        }
    }

    // Package info popup (modules/pkginfo): {source, name} or null (closed).
    property var infoFor: null

    function info(source: string, name: string): void {
        infoFor = {
            source: source,
            name: name
        };
    }

    // kind: "all" | "repo" | "aur" | "mise" (the matching `[updates] command*`).
    function run(kind: string): void {
        const argv = ["env", "NSH_QML=" + Paths.shellDir + "/shell.qml", "sh", "-c", wrapper, "sh", Paths.repoDir + "/bin/nsh"].concat(commands[kind] ?? command);
        Terminal.run(argv, Config.get("updates.terminal", []));
    }

    Timer {
        running: true
        repeat: true
        triggeredOnStart: true
        interval: Math.max(5, Config.get("bar.updatesInterval", 60)) * 60000
        onTriggered: root.check()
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
            root.run("all");
        }
        function info(source: string, name: string): void {
            root.info(source, name);
        }
        function closeInfo(): void {
            root.infoFor = null;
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
