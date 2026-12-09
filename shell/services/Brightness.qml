pragma ComponentBehavior: Bound
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "ddcutil.js" as Ddc

// External-monitor brightness over DDC/CI (ddcutil). Acts on the focused output.
// A press updates the cached value and the OSD at once, then writes the absolute
// value (`--noverify --skip-ddc-checks`: ~70 ms instead of ~650 ms with
// verify + read-back). At most one ddcutil runs per display (= bus); presses
// made meanwhile collapse into the latest target.
// shortcut: values are read only at start, so changes made with the monitor's
// own buttons are not seen; re-read on adjust if that matters.
// nsh brightness up|down <step>
Singleton {
    id: root

    // output -> { bus, value, max, sent }; value/max are -1 until first read.
    property var displays: ({})
    property var busy: ({}) // output -> true while its ddcutil runs
    property var warned: ({})

    // After every change, with the new value.
    signal changed(output: string, percent: real)

    function up(step: int): void {
        adjust(Compositor.focusedOutput, step);
    }

    function down(step: int): void {
        adjust(Compositor.focusedOutput, -step);
    }

    function adjust(output: string, delta: int): void {
        const d = displays[output];
        if (!d || d.max <= 0) {
            if (!warned[output]) {
                warned[output] = true;
                console.warn("brightness: no DDC/CI display (or no value yet) for output '" + output + "'");
            }
            return;
        }
        d.value = Ddc.step(d.value, d.max, delta);
        changed(output, d.value / d.max);
        send(output);
    }

    // Write the cached value unless it is already on the monitor or a write runs.
    function send(output: string): void {
        const d = displays[output];
        if (busy[output] || d.value === d.sent)
            return;
        busy[output] = true;
        d.sent = d.value;
        job.createObject(root, {
            output,
            command: ["ddcutil", "--bus", String(d.bus), "--noverify", "--skip-ddc-checks", "setvcp", "10", String(d.value)]
        });
    }

    function finish(output: string, text: string): void {
        delete busy[output];
        const d = displays[output];
        const vcp = Ddc.parseGetvcp(text);
        if (vcp) { // the start-up read
            d.value = d.sent = vcp.value;
            d.max = vcp.max;
        }
        send(output);
    }

    Component {
        id: job

        Process {
            id: proc

            required property string output

            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    root.finish(proc.output, this.text);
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
                        max: -1,
                        sent: -1
                    };
                root.displays = map;
                for (const output in map) {
                    root.busy[output] = true;
                    job.createObject(root, {
                        output,
                        command: ["ddcutil", "--bus", String(map[output].bus), "getvcp", "10", "--brief"]
                    });
                }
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
