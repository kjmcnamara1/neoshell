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
        compare(S.regionKey(Qt.Key_Space, " "), "shelf");
        compare(S.regionKey(Qt.Key_O, "o"), "swap");
        compare(S.regionKey(Qt.Key_Tab, "\t"), "aspect");
        compare(S.regionKey(Qt.Key_Backtab, ""), "aspect_prev");
        compare(S.regionKey(Qt.Key_A, "\x01", true), "whole");
        compare(S.regionKey(Qt.Key_Return, "\r"), "capture");
        compare(S.regionKey(Qt.Key_E, "e"), "edit");
        compare(S.regionKey(Qt.Key_M, "m"), "mode");
        compare(S.regionKey(Qt.Key_M, "M"), "mode_prev");
        compare(S.regionKey(Qt.Key_S, "s"), "scroll");
        compare(S.regionKey(Qt.Key_R, "r"), "restore");
        compare(S.regionKey(Qt.Key_P, "p"), "parse");
        compare(S.regionKey(Qt.Key_P, "P"), "parse_prev");
        compare(S.regionKey(Qt.Key_X, "x"), "");
        compare(S.nextPurpose("save", 1), "ocr");
        compare(S.nextPurpose("qr", 1), "save");
        compare(S.nextPurpose("save", -1), "qr");
    }

    function test_modes() {
        compare(S.nextMode("smart", 1), "window");
        compare(S.nextMode("all", 1), "smart");
        compare(S.nextMode("smart", -1), "all");
        compare(S.nextMode("bogus", 1), "window");
        verify(!S.isDrag({
            x: 0,
            y: 0
        }, {
            x: 3,
            y: 2
        }));
        verify(S.isDrag({
            x: 0,
            y: 0
        }, {
            x: 4,
            y: 2
        }));
    }

    function test_aspect_lock() {
        let s = S.anchor(S.create(100, 100));
        s = S.hover(s, 150, 110, b); // 50 x 10 drag
        compare(S.rect(s, 1), {
            x: 100,
            y: 100,
            width: 50,
            height: 50
        });
        compare(S.rect(s, 16 / 9), {
            x: 100,
            y: 100,
            width: 50,
            height: 28
        });
        s = S.hover(s, 90, 40, b); // up-left 10 x 60
        compare(S.rect(s, 3 / 4), {
            x: 55,
            y: 40,
            width: 45,
            height: 60
        });
        compare(S.rect(s, 0), {
            x: 90,
            y: 40,
            width: 10,
            height: 60
        });
    }

    // Two columns (one with two tiles) on DP-1 under a 40 px bar, gap 16;
    // a floating window; DP-2's active workspace empty.
    function lay(col, row, w, h) {
        return {
            pos_in_scrolling_layout: [col, row],
            tile_size: [w, h],
            tile_pos_in_workspace_view: null,
            window_offset_in_tile: [0, 0]
        };
    }

    function test_window_rects() {
        const wss = [
            {
                id: 1,
                output: "DP-1",
                is_active: true,
                active_window_id: 11
            },
            {
                id: 2,
                output: "DP-2",
                is_active: true,
                active_window_id: null
            },
            {
                id: 3,
                output: "DP-1",
                is_active: false,
                active_window_id: 30
            }
        ];
        const fl = lay(0, 0, 400, 300);
        fl.pos_in_scrolling_layout = null;
        fl.tile_pos_in_workspace_view = [500, 600];
        const wins = [
            {
                id: 10,
                workspace_id: 1,
                is_floating: false,
                layout: lay(1, 1, 1000, 1368)
            },
            {
                id: 11,
                workspace_id: 1,
                is_floating: false,
                layout: lay(2, 1, 1200, 676)
            },
            {
                id: 12,
                workspace_id: 1,
                is_floating: false,
                layout: lay(2, 2, 1200, 676)
            },
            {
                id: 13,
                workspace_id: 1,
                is_floating: true,
                layout: fl
            },
            {
                id: 30,
                workspace_id: 3,
                is_floating: false,
                layout: lay(1, 1, 500, 500)
            }
        ];
        const r = S.windowRects(wins, wss, outs, 40);
        compare(r.map(x => x.id), [13, 10, 11, 12]);
        compare(r[0], {
            id: 13,
            x: 500,
            y: 600,
            width: 400,
            height: 300,
            floating: true
        });
        compare(r[1], {
            id: 10,
            x: 16,
            y: 56,
            width: 1000,
            height: 1368,
            floating: false
        });
        compare(r[2], {
            id: 11,
            x: 1032,
            y: 56,
            width: 1200,
            height: 676,
            floating: false
        });
        compare(r[3], {
            id: 12,
            x: 1032,
            y: 748,
            width: 1200,
            height: 676,
            floating: false
        });
        compare(S.windowAt(r, {
            x: 600,
            y: 700
        }).id, 13, "floating on top");
        compare(S.windowAt(r, {
            x: 1100,
            y: 800
        }).id, 12);
        compare(S.windowAt(r, {
            x: 3000,
            y: 10
        }), null);
    }

    function test_window_rects_scroll_to_focused() {
        const wss = [
            {
                id: 1,
                output: "DP-1",
                is_active: true,
                active_window_id: 3
            }
        ];
        const wins = [1, 2, 3].map(i => ({
                    id: i,
                    workspace_id: 1,
                    is_floating: false,
                    layout: lay(i, 1, 1200, 1368)
                }));
        const r = S.windowRects(wins, wss, outs, 40);
        // columns at 16, 1232, 2448; the focused one ends at 3648 + 16 gap: view 1104
        compare(r.map(x => [x.id, x.x]), [[1, -1088], [2, 128], [3, 1344]]);
    }
}
