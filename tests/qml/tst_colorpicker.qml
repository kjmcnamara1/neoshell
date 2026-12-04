import QtQuick
import QtTest
import "../../shell/modules/colorpicker/colorpicker.js" as C

TestCase {
    name: "ColorPicker"

    function test_formats() {
        const c = {
            r: 255,
            g: 128,
            b: 0
        };
        compare(C.format(c, "hex"), "#ff8000");
        compare(C.format(c, "rgb"), "rgb(255, 128, 0)");
        compare(C.format(c, "hsl"), "hsl(30, 100%, 50%)");
        compare(C.format(c, "bogus"), "#ff8000");
        compare(C.format({
            r: 0,
            g: 0,
            b: 0
        }, "hsl"), "hsl(0, 0%, 0%)");
        compare(C.format({
            r: 255,
            g: 255,
            b: 255
        }, "hsl"), "hsl(0, 0%, 100%)");
        compare(C.format({
            r: 30,
            g: 60,
            b: 200
        }, "hsl"), "hsl(229, 74%, 45%)");
        compare(C.format({
            r: 200,
            g: 30,
            b: 120
        }, "hsl"), "hsl(328, 74%, 45%)");
    }

    function test_cycle() {
        compare(C.nextFormat("hex"), "rgb");
        compare(C.nextFormat("rgb"), "hsl");
        compare(C.nextFormat("hsl"), "hex");
        compare(C.nextFormat("nope"), "rgb");
    }

    function test_fromUnit_and_parse() {
        compare(C.fromUnit(1, 0.5, 0), {
            r: 255,
            g: 128,
            b: 0
        });
        compare(C.parseHex("#0a0B0c"), {
            r: 10,
            g: 11,
            b: 12
        });
        compare(C.parseHex("red"), null);
    }

    function test_history() {
        let h = [];
        for (let i = 0; i < 25; i++)
            h = C.pushHistory(h, {
                r: i,
                g: 0,
                b: 0
            }, 20);
        compare(h.length, 20);
        compare(h[0], "#180000");
        h = C.pushHistory(h, {
            r: 10,
            g: 0,
            b: 0
        }, 20);
        compare(h[0], "#0a0000");
        compare(h.length, 20);
        compare(h.filter(e => e === "#0a0000").length, 1);
    }

    function test_devicePixel_scale() {
        // 1.5 scale: logical 100.5 → device 150.75 → 150
        compare(C.devicePixel(100.5, 10, 1.5, 3840, 2160), {
            x: 150,
            y: 15
        });
        compare(C.devicePixel(2560, 1440, 1.5, 3840, 2160), {
            x: 3839,
            y: 2159
        });
        compare(C.devicePixel(-1, 0, 1, 100, 100).x, 0);
    }
}
