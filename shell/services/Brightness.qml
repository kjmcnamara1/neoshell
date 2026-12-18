pragma ComponentBehavior: Bound
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "ddcutil.js" as Ddc
import "backlight.js" as Bl

// Brightness of the focused output: DDC/CI (ddcutil) for external monitors,
// the sysfs backlight for a laptop panel (which has no DDC display; written
// through logind's SetBrightness, since the sysfs file is root-only here,
// with a direct write as fallback when no session was found).
// A press updates the cached value and the OSD at once, then writes the absolute
// value (`--noverify --skip-ddc-checks`: ~70 ms instead of ~650 ms with
// verify + read-back). At most one ddcutil runs per display (= bus); presses
// made meanwhile collapse into the latest target.
// shortcut: values are read only at start, so changes made with the monitor's
// own buttons (or Fn keys) are not seen; re-read on adjust if that matters.
// nsh brightness up|down <step>
Singleton {
    id: root

    // output -> { bus, value, max, sent }; value/max are -1 until first read.
    property var displays: ({})
    property var busy: ({}) // output -> true while its ddcutil runs
    property var warned: ({})
    property var backlight: null // { name, value, max } from /sys/class/backlight
    property string sessionPath: "" // logind session owning the seat, for SetBrightness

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
        if (d && d.max > 0) {
            d.value = Ddc.step(d.value, d.max, delta);
            changed(output, d.value / d.max);
            send(output);
            return;
        }
        // Laptop panels (eDP/LVDS/DSI, or focused output unknown) use the backlight.
        if (backlight && (output === "" || /^(eDP|LVDS|DSI)-/.test(output))) {
            backlight.value = Ddc.step(backlight.value, backlight.max, delta);
            changed(output, backlight.value / backlight.max);
            sendBacklight();
            return;
        }
        if (!warned[output]) {
            warned[output] = true;
            console.warn("brightness: no DDC/CI display or backlight (or no value yet) for output '" + output + "'");
        }
    }

    function sendBacklight(): void {
        if (sessionPath)
            Quickshell.execDetached(["busctl", "call", "org.freedesktop.login1", sessionPath, "org.freedesktop.login1.Session", "SetBrightness", "ssu", "backlight", backlight.name, String(backlight.value)]);
        else
            Quickshell.execDetached(["sh", "-c", 'printf %s "$1" > "/sys/class/backlight/$2/brightness"', "sh", String(backlight.value), backlight.name]);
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

    // Read the backlight device (if any) and the logind session owning the seat.
    Process {
        running: true
        command: ["sh", "-c", 'for d in /sys/class/backlight/*; do [ -e "$d/brightness" ] && printf "%s %s %s " "${d##*/}" "$(cat "$d/brightness")" "$(cat "$d/max_brightness")"; done']
        stdout: StdioCollector {
            onStreamFinished: root.backlight = Bl.parse(this.text)
        }
    }

    Process {
        running: true
        // bare `loginctl show-user` prints nothing here; the uid is required
        command: ["sh", "-c", 'loginctl show-user "$(id -u)" -p Display --value']
        stdout: StdioCollector {
            onStreamFinished: {
                const id = this.text.trim();
                if (id)
                    root.sessionPath = "/org/freedesktop/login1/session/" + id;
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
