import QtQuick
import QtTest
import "../../shell/modules/outputs/outputsview.js" as V

TestCase {
    name: "OutputsView"

    function test_logicalSize() {
        compare(V.logicalSize({
            mode: "3840x2160@59.997",
            scale: 1.5
        }, {}), [2560, 1440]);
        compare(V.logicalSize({
            mode: "1920x1080@60.000",
            scale: 1,
            transform: "flipped-90"
        }, {}), [1080, 1920]);
        compare(V.logicalSize({
            id: "a",
            mode: ""
        }, {
            a: [800, 600]
        }), [800, 600]);
        compare(V.logicalSize({
            id: "b"
        }, {}), [1920, 1080]);
    }

    function test_rectsFitAndCentre() {
        const r = V.rects([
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
                position: [1000, 0]
            },
            {
                id: "off",
                enabled: false,
                mode: "1000x500",
                position: [2000, 0]
            }
        ], {}, 300, 300);
        compare(r.length, 3); // disabled outputs stay, flagged
        compare(r[0].x, 0);
        compare(r[0].w, 100);
        compare(r[0].y, 125); // 3000×500 into 300×300: k = 0.1, 50 high, centred
        compare(r[1].x, 100);
        compare([r[2].x, r[2].enabled, r[0].enabled], [200, false, true]);
        compare(r[0].focus, false);
    }

    function test_rectsEmpty() {
        compare(V.rects([], {}, 100, 100), []);
        compare(V.rects(null, {}, 100, 100), []);
    }

    function test_displayName() {
        compare(V.displayName("Dell Inc. DELL S3221QS X", {
            make: "Dell Inc.",
            model: "DELL S3221QS"
        }), "Dell S3221QS");
        compare(V.displayName("Acer Technologies S241HL L1", null), "Technologies S241HL");
    }

    function test_identifyNumbers() {
        compare(V.identifyNumbers([
            {
                connector: "HDMI-A-1"
            },
            {
                connector: "DP-2"
            },
            {
                connector: "DP-10"
            },
            {}
        ]), {
            "DP-10": 1,
            "DP-2": 2,
            "HDMI-A-1": 3
        });
    }

    function test_shortName() {
        compare(V.shortName("Dell Inc. DELL S3221QS ABC"), "DELL S3221QS");
        compare(V.shortName("HDMI-A-1"), "HDMI-A-1");
    }
}
