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
        compare(E.scale([{
                id: "a",
                scale: 0.5
            }], 0, -1)[0].scale, 0.5);
        compare(E.scale([{
                id: "a",
                scale: 4
            }], 0, 1)[0].scale, 4);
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

    function test_nextMode() {
        const modes = ["1000x500@60.000", "800x600@60.000"];
        compare(E.nextMode([{
                id: "a",
                mode: "1000x500@60.000"
            }], 0, modes)[0].mode, "800x600@60.000");
        compare(E.nextMode([{
                id: "a",
                mode: "odd"
            }], 0, modes)[0].mode, "1000x500@60.000");
        compare(E.nextMode(two, 0, [])[0].mode, "1000x500");
    }
}
