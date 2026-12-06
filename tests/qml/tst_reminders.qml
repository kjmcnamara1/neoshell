import QtQuick
import QtTest
import "../../shell/services/reminders.js" as R

TestCase {
    name: "Reminders"

    // 2026-12-04 10:00 local
    readonly property real now: new Date(2026, 11, 4, 10, 0, 0).getTime()

    function test_durations() {
        compare(R.parse("10m tea", now), {
            at: now + 600000,
            text: "tea"
        });
        compare(R.parse("1h30m stand up and stretch", now).at, now + 5400000);
        compare(R.parse("90s x", now).at, now + 90000);
        compare(R.parse("2H x", now).at, now + 7200000);
        verify(R.parse("0m x", now).error);
    }

    function test_clock() {
        compare(R.parse("14:30 call", now).at, new Date(2026, 11, 4, 14, 30).getTime());
        compare(R.parse("9:05 tomorrow it is", now).at, new Date(2026, 11, 5, 9, 5).getTime());
        compare(R.parse("7pm dinner", now).at, new Date(2026, 11, 4, 19, 0).getTime());
        compare(R.parse("12am midnight", now).at, new Date(2026, 11, 5, 0, 0).getTime());
        compare(R.parse("12:15pm lunch", now).at, new Date(2026, 11, 4, 12, 15).getTime());
        verify(R.parse("25:00 x", now).error);
        verify(R.parse("13pm x", now).error);
    }

    function test_errors() {
        verify(R.parse("", now).error);
        verify(R.parse("10m", now).error, "needs text");
        verify(R.parse("soon tea", now).error);
        verify(R.parse("14 tea", now).error, "bare number is not a time");
    }

    function test_due() {
        const d = R.due([
            {
                at: 5,
                text: "a"
            },
            {
                at: 15,
                text: "b"
            }
        ], 10);
        compare(d.fire.map(r => r.text), ["a"]);
        compare(d.keep.map(r => r.text), ["b"]);
    }
}
