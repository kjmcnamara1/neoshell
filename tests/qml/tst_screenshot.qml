import QtQuick
import QtTest
import "../../shell/modules/screenshot/screenshot.js" as S
import "../../shell/components/freeze.js" as F

TestCase {
    name: "Screenshot"

    // Two outputs side by side, the right one 1.5-scaled (2560x1440 logical).
    readonly property var outs: [
        {
            name: "DP-1",
            x: 0,
            y: 0,
            width: 2560,
            height: 1440
        },
        {
            name: "DP-2",
            x: 2560,
            y: 0,
            width: 2560,
            height: 1440
        }
    ]
    readonly property var b: F.bounds(outs)

    function test_bounds_and_outputAt() {
        compare(b, {
            x: 0,
            y: 0,
            width: 5120,
            height: 1440
        });
        compare(F.outputAt(outs, {
            x: 3000,
            y: 10
        }).name, "DP-2");
        compare(F.outputAt(outs, {
            x: 9999,
            y: 10
        }).name, "DP-1");
        compare(F.bounds([]), null);
    }

    function test_idle_hover_and_nudge_clamp() {
        let s = S.create(100, 100);
        compare(s.phase, "idle");
        compare(S.rect(s), null);
        s = S.hover(s, 200, 50, b);
        compare(s.cursor, {
            x: 200,
            y: 50
        });
        s = S.nudge(s, -500, 0, b);
        compare(s.cursor.x, 0);
        s = S.nudge(s, 0, 5000, b);
        compare(s.cursor.y, 1440);
    }

    function test_keyboard_region() {
        let s = S.create(100, 100);
        s = S.anchor(s);
        compare(s.phase, "anchoring");
        s = S.nudge(s, 40, 20, b);
        compare(S.rect(s), {
            x: 100,
            y: 100,
            width: 40,
            height: 20
        });
        // o swaps the active corner: nudging now moves the top-left.
        s = S.swap(s);
        s = S.nudge(s, -10, 0, b);
        compare(S.rect(s), {
            x: 90,
            y: 100,
            width: 50,
            height: 20
        });
        compare(S.geometry(S.rect(s)), "90,100 50x20");
        // hover still resizes while anchoring
        s = S.hover(s, 0, 0, b);
        compare(S.rect(s), {
            x: 0,
            y: 0,
            width: 140,
            height: 120
        });
    }

    function test_mouse_drag_settles() {
        let s = S.create(0, 0);
        s = S.press(s, 10, 10, b);
        verify(s.dragging);
        s = S.hover(s, 30, 40, b);
        s = S.release(s, 30, 40, b);
        compare(s.phase, "selecting");
        // settled: hover no longer moves it, keys still do
        s = S.hover(s, 500, 500, b);
        compare(S.rect(s), {
            x: 10,
            y: 10,
            width: 20,
            height: 30
        });
        s = S.nudge(s, 1, 1, b);
        compare(S.rect(s).width, 21);
        // a fresh press starts over
        s = S.press(s, 100, 100, b);
        compare(s.phase, "anchoring");
        compare(S.rect(s), null);
    }

    function test_click_without_drag_is_idle() {
        let s = S.press(S.create(0, 0), 10, 10, b);
        s = S.release(s, 10, 10, b);
        compare(s.phase, "idle");
        compare(s.anchor, null);
    }

    function test_whole_output() {
        const s = S.whole(S.create(3000, 5), F.outputAt(outs, {
            x: 3000,
            y: 5
        }));
        compare(s.phase, "selecting");
        compare(S.geometry(S.rect(s)), "2560,0 2560x1440");
    }

    function test_rect_rounds_fractional_points() {
        let s = S.anchor(S.create(10.4, 10.6));
        s = S.hover(s, 20.5, 30.2, b);
        compare(S.rect(s), {
            x: 10,
            y: 11,
            width: 11,
            height: 19
        });
    }

    function test_overlay_keys() {
        compare(F.overlayKey(Qt.Key_Escape, "", false, 20, 1).cmd, "cancel");
        compare(F.overlayKey(Qt.Key_Q, "q", false, 20, 1).cmd, "cancel");
        compare(F.overlayKey(Qt.Key_H, "h", false, 20, 1), {
            cmd: "nudge",
            dx: -20,
            dy: 0
        });
        compare(F.overlayKey(Qt.Key_J, "J", true, 20, 1), {
            cmd: "nudge",
            dx: 0,
            dy: 1
        });
        // colour picker steps: hjkl 1, HJKL 10
        compare(F.overlayKey(Qt.Key_L, "L", true, 1, 10).dx, 10);
        compare(F.overlayKey(Qt.Key_Up, "", false, 20, 1).dy, -20);
        compare(F.overlayKey(Qt.Key_Up, "", true, 20, 1).dy, -1);
        compare(F.overlayKey(Qt.Key_V, "v", false, 20, 1), null);
    }

    function test_region_keys() {
        compare(S.regionKey(Qt.Key_V, "v"), "anchor");
        compare(S.regionKey(Qt.Key_Space, " "), "anchor");
        compare(S.regionKey(Qt.Key_O, "o"), "swap");
        compare(S.regionKey(Qt.Key_Tab, "\t"), "whole");
        compare(S.regionKey(Qt.Key_Return, "\r"), "capture");
        compare(S.regionKey(Qt.Key_E, "e"), "edit");
        compare(S.regionKey(Qt.Key_X, "x"), "");
    }
}
