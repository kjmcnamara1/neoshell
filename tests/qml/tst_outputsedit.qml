import QtQuick
import QtTest
import "../../shell/modules/outputs/outputsedit.js" as E

TestCase {
    name: "OutputsEdit"

    readonly property var two: [
        {
            id: "L",
            mode: "1000x500",
            scale: 1,
            position: [0, 0]
        },
        {
            id: "R",
            mode: "1000x500",
            scale: 1,
            position: [1100, 0]
        }
    ]

    function test_moveWithoutSnap() {
        const out = E.move(two, 1, -10, 3, {}, false);
        compare(out[1].position, [1090, 3]);
        compare(two[1].position, [1100, 0]); // input untouched
    }

    function test_moveSnapsToNeighbourEdge() {
        // R's left edge at 1090 is within SNAP of L's right edge (1000)? no: 90 > 24.
        compare(E.move(two, 1, -10, 0, {}, true)[1].position, [1090, 0]);
        // At 1020 it snaps to 1000.
        compare(E.move(two, 1, -80, 0, {}, true)[1].position, [1000, 0]);
        // Vertical: tops align when within SNAP.
        compare(E.move(two, 1, 0, 10, {}, true)[1].position, [1100, 0]);
    }

    function test_moveIgnoresDisabledNeighbours() {
        const t = E.toggle(two, 0);
        compare(E.move(t, 1, -80, 0, {}, true)[1].position, [1020, 0]);
    }

    function test_scale() {
        compare(E.scale(two, 0, 1)[0].scale, 1.25);
        compare(E.scale([
            {
                id: "a",
                scale: 0.5
            }
        ], 0, -1)[0].scale, 0.5);
        compare(E.scale([
            {
                id: "a",
                scale: 4
            }
        ], 0, 1)[0].scale, 4);
    }

    function test_rotateCycles() {
        let o = two;
        const seen = [];
        for (let k = 0; k < 8; k++) {
            o = E.rotate(o, 0);
            seen.push(o[0].transform);
        }
        compare(seen[0], "90");
        compare(seen[7], "normal");
    }

    function test_toggle() {
        compare(E.toggle(two, 0)[0].enabled, false);
        compare(E.toggle(E.toggle(two, 0), 0)[0].enabled, true);
    }

    function test_focus() {
        const f = E.focus(E.focus(two, 0), 1);
        compare(f[0].focus, undefined);
        compare(f[1].focus, true);
        compare(E.focus(f, 1)[1].focus, undefined);
        compare(two[0].focus, undefined);
    }

    function test_nextMode() {
        const modes = ["1000x500@60.000", "800x600@60.000"];
        compare(E.nextMode([
            {
                id: "a",
                mode: "1000x500@60.000"
            }
        ], 0, modes)[0].mode, "800x600@60.000");
        compare(E.nextMode([
            {
                id: "a",
                mode: "odd"
            }
        ], 0, modes)[0].mode, "1000x500@60.000");
        compare(E.nextMode(two, 0, [])[0].mode, "1000x500");
    }

    function test_previewCommandsSendsOnlyChanges() {
        const conn = {
            L: "DP-1",
            R: "HDMI-A-1"
        };
        compare(E.previewCommands(two, two, conn), []);
        let to = E.scale(E.move(two, 1, 5, 0, {}, false), 1, 1);
        compare(E.previewCommands(two, to, conn), [["niri", "msg", "output", "HDMI-A-1", "scale", "1.25"], ["niri", "msg", "output", "HDMI-A-1", "position", "set", "--", "1105", "0"]]);
        // Reverting is the same diff the other way.
        compare(E.previewCommands(to, two, conn), [["niri", "msg", "output", "HDMI-A-1", "scale", "1"], ["niri", "msg", "output", "HDMI-A-1", "position", "set", "--", "1100", "0"]]);
    }

    function test_previewCommandsNegativePosition() {
        // clap reads "-30" as a flag unless it follows `--`.
        compare(E.previewCommands(two, E.move(two, 0, -30, 0, {}, false), {
            L: "DP-1"
        }), [["niri", "msg", "output", "DP-1", "position", "set", "--", "-30", "0"]]);
    }

    function test_previewCommandsOnOffAndUnconnected() {
        const off = E.toggle(E.rotate(two, 0), 0);
        // Turning off sends only `off`; unconnected outputs are skipped.
        compare(E.previewCommands(two, off, {
            L: "DP-1"
        }), [["niri", "msg", "output", "DP-1", "off"]]);
        compare(E.previewCommands(off, two, {
            L: "DP-1"
        }), [["niri", "msg", "output", "DP-1", "on"], ["niri", "msg", "output", "DP-1", "mode", "1000x500"], ["niri", "msg", "output", "DP-1", "scale", "1"], ["niri", "msg", "output", "DP-1", "transform", "normal"], ["niri", "msg", "output", "DP-1", "position", "set", "--", "0", "0"]]);
        // The switcher's own screen is never turned off.
        compare(E.previewCommands(two, off, {
            L: "DP-1"
        }, "DP-1"), []);
        compare(E.previewCommands(two, E.rotate(two, 1), {
            L: "DP-1"
        }), []);
    }

    function test_neighbour() {
        // 2x2 grid of 100x100 at (0,0) (100,0) (0,100) (100,100), plus a wide one below
        const o = [[0, 0], [100, 0], [0, 100], [100, 100]].map((p, k) => ({
                    id: "o" + k,
                    mode: "100x100",
                    position: p
                }));
        compare(E.neighbour(o, 0, 1, 0, {}), 1);
        compare(E.neighbour(o, 0, 0, 1, {}), 2);
        compare(E.neighbour(o, 3, -1, 0, {}), 2);
        compare(E.neighbour(o, 3, 0, -1, {}), 1);
        compare(E.neighbour(o, 0, -1, 0, {}), 0); // nothing to the left
    }
}
