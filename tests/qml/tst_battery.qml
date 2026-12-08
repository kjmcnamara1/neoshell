import QtQuick
import QtTest
import "../../shell/modules/bar/widgets/battery.js" as B

TestCase {
    name: "Battery"

    function test_parseHistoryDropsGapPadding() {
        const pts = B.parseHistory("([(uint32 300, 68.0, uint32 0), (200, 83.5, 2), (100, 0.0, 0), (100, 97.0, 1)],)");
        compare(pts.length, 3);
        compare(pts[0].t, 100);
        compare(pts[0].pct, 97);
        compare(pts[0].state, 1);
        compare(pts[2].pct, 68);
    }

    function test_parseHistoryEmpty() {
        compare(B.parseHistory("([],)").length, 0);
        compare(B.parseHistory("").length, 0);
    }

    function test_hourlyBinsAverageAndGaps() {
        const now = 10 * 3600;
        const pts = [
            {
                t: now - 100,
                pct: 40,
                state: 2
            },
            {
                t: now - 200,
                pct: 60,
                state: 1
            },
            {
                t: now - 3 * 3600 + 50,
                pct: 90,
                state: 1
            }
        ];
        const bins = B.hourly(pts, now, 4);
        compare(bins.length, 4);
        compare(bins[3].pct, 50);
        compare(bins[3].state, 2);
        compare(bins[2], null);
        compare(bins[1].pct, 90);
        compare(bins[0], null);
    }

    function test_rateSignAndIdle() {
        compare(B.rate(12.44, true), "+12.4 W");
        compare(B.rate(-8.1, false), "−8.1 W");
        compare(B.rate(0, false), "—");
    }

    function test_duration() {
        compare(B.duration(0), "—");
        compare(B.duration(42 * 60), "42 min");
        compare(B.duration(65 * 60), "1 h 05 min");
    }

    function test_glyphFullAndCharging() {
        compare(B.glyph(100, false), String.fromCodePoint(0xF0079));
        compare(B.glyph(5, false), String.fromCodePoint(0xF007A));
        compare(B.glyph(5, true), String.fromCodePoint(0xF089C));
    }
}
