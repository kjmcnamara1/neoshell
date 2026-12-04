pragma ComponentBehavior: Bound
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "ddcutil.js" as Ddc

// External-monitor brightness over DDC/CI (ddcutil). Acts on the focused output.
// ddcutil is slow (~100-350 ms per call), so presses are coalesced into one
// pending delta per display and at most one ddcutil runs per display (= bus).
// nsh brightness up|down <step>
Singleton {
    id: root

    // niri output -> { bus, value, max }; value/max are -1 until first read.
    property var displays: ({})
    property var pending: ({}) // output -> summed percent delta not yet sent
    property var busy: ({}) // output -> true while its ddcutil runs
    property var warned: ({})

    // After every change, with the value read back from the monitor.
    signal changed(output: string, percent: real)

    function up(step: int): void {
        adjust(Niri.focusedOutput, step);
    }

    function down(step: int): void {
        adjust(Niri.focusedOutput, -step);
    }

    function adjust(output: string, delta: int): void {
        if (!displays[output]) {
            if (!warned[output]) {
                warned[output] = true;
                console.warn("brightness: no DDC/CI display for output '" + output + "'");
            }
            return;
        }
        pending[output] = (pending[output] || 0) + delta;
        debounce.restart();
    }

    function flush(): void {
        for (const output in pending)
            if (!busy[output])
                run(output, true);
    }

    // setvcp the pending delta (if any), then getvcp the real value.
    function run(output: string, notify: bool): void {
        const delta = pending[output] || 0;
        delete pending[output];
        if (delta === 0 && notify)
            return; // presses cancelled out
        const bus = String(displays[output].bus);
        const command = delta === 0 ? ["ddcutil", "--bus", bus, "getvcp", "10", "--brief"] : ["sh", "-c", 'ddcutil --bus "$1" setvcp 10 "$2" "$3"; ddcutil --bus "$1" getvcp 10 --brief', "sh", bus, delta > 0 ? "+" : "-", String(Math.abs(delta))];
        busy[output] = true;
        job.createObject(root, {
            output,
            notify,
            command
        });
    }

    function finish(output: string, notify: bool, text: string): void {
        delete busy[output];
        const vcp = Ddc.parseGetvcp(text);
        if (vcp) {
            displays[output].value = vcp.value;
            displays[output].max = vcp.max;
            if (notify)
                changed(output, vcp.value / vcp.max);
        } else {
            console.warn("brightness: unreadable ddcutil output for", output + ":", text.trim());
        }
        if (pending[output] !== undefined)
            run(output, true);
    }

    Timer {
        id: debounce

        interval: 150
        onTriggered: root.flush()
    }

    Component {
        id: job

        Process {
            id: proc

            required property string output
            required property bool notify

            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    root.finish(proc.output, proc.notify, this.text);
                    proc.destroy();
                }
            }
        }
    }

    // Detect once at start, then read each display's current value.
    Process {
        running: true
        command: ["ddcutil", "detect", "--brief"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = Ddc.parseDetect(this.text);
                const map = {};
                for (const output in found)
                    map[output] = {
                        bus: found[output],
                        value: -1,
                        max: -1
                    };
                root.displays = map;
                for (const output in map)
                    root.run(output, false);
            }
        }
    }

    IpcHandler {
        target: "brightness"

        function up(step: int): void {
            root.up(step);
        }
        function down(step: int): void {
            root.down(step);
        }
    }
}
