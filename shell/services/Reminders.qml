pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "reminders.js" as R

// Timed reminders (ShellState `reminders`, so they survive restarts; ones
// missed while the shell was down fire at start). Each fires once as a
// critical notification through whichever daemon owns the bus.
// nsh reminders add "<when> <text>" | list | clear
Singleton {
    id: root

    readonly property var list: ShellState.get("reminders", [])

    // Returns "" or an error for the input line.
    function add(line: string): string {
        const r = R.parse(line, Date.now());
        if (r.error)
            return r.error;
        ShellState.set("reminders", list.concat([r]).sort((a, b) => a.at - b.at));
        return "";
    }

    function check(): void {
        const d = R.due(list, Date.now());
        if (d.fire.length === 0)
            return;
        ShellState.set("reminders", d.keep.length > 0 ? d.keep : null);
        for (const r of d.fire)
            Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Reminder", "-i", "alarm-symbolic", "Reminder", r.text]);
    }

    Timer {
        running: root.list.length > 0
        repeat: true
        triggeredOnStart: true
        interval: 5000
        onTriggered: root.check()
    }

    IpcHandler {
        target: "reminders"

        function add(line: string): string {
            return root.add(line) || "ok";
        }
        function list(): string {
            return JSON.stringify(root.list.map(r => ({
                        at: new Date(r.at).toLocaleString(),
                        text: r.text
                    })));
        }
        function clear(): void {
            ShellState.set("reminders", null);
        }
    }
}
