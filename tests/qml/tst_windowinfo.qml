import QtQuick
import QtTest
import "../../shell/modules/windowinfo/windowinfo.js" as W

TestCase {
    name: "WindowInfo"

    readonly property var win: ({
            id: 5,
            title: "tuios ~",
            app_id: "com.mitchellh.ghostty",
            pid: 27892,
            workspace_id: 2,
            is_focused: true,
            is_floating: false,
            is_urgent: false,
            layout: {
                pos_in_scrolling_layout: [1, 2],
                tile_size: [2528.0, 1368.4],
                window_size: [2528, 1368],
                tile_pos_in_workspace_view: null,
                window_offset_in_tile: [0.0, 0.0]
            }
        })
    readonly property var workspaces: [
        {
            id: 1,
            idx: 1,
            name: null,
            output: "DP-3"
        },
        {
            id: 2,
            idx: 3,
            name: "web",
            output: "HDMI-A-1"
        }
    ]

    function value(rows, label) {
        const r = rows.find(x => x.label === label);
        return r ? r.value : undefined;
    }

    function test_parseProc() {
        compare(W.parseProc("/usr/bin/ghostty\nghostty --gtk \n/home/kjm\n"), {
            exe: "/usr/bin/ghostty",
            cmd: "ghostty --gtk",
            cwd: "/home/kjm"
        });
        compare(W.parseProc(""), {
            exe: "",
            cmd: "",
            cwd: ""
        });
    }

    function test_rowsNull() {
        compare(W.rows(null, workspaces, null), []);
    }

    function test_rows() {
        const rows = W.rows(win, workspaces, {
            exe: "/usr/bin/ghostty",
            cmd: "ghostty",
            cwd: ""
        });
        compare(rows[0].label, "Title");
        compare(value(rows, "Title"), "tuios ~");
        compare(value(rows, "App ID"), "com.mitchellh.ghostty");
        compare(value(rows, "Window ID"), "5");
        compare(value(rows, "PID"), "27892");
        compare(value(rows, "Workspace"), "3 · web (id 2)");
        compare(value(rows, "Output"), "HDMI-A-1");
        compare(value(rows, "Floating"), "no");
        compare(value(rows, "Focused"), "yes");
        compare(value(rows, "Urgent"), "no");
        compare(value(rows, "Position"), "column 1, tile 2");
        compare(value(rows, "Tile size"), "2528 × 1368");
        compare(value(rows, "Window size"), "2528 × 1368");
        compare(value(rows, "Offset in tile"), "0, 0");
        compare(value(rows, "Tile position"), undefined);
        compare(value(rows, "Executable"), "/usr/bin/ghostty");
        compare(value(rows, "Command"), "ghostty");
        compare(value(rows, "Working dir"), undefined);
    }

    function test_rowsFloatingUnnamed() {
        const w = Object.assign({}, win, {
            workspace_id: 1,
            is_floating: true,
            layout: {
                pos_in_scrolling_layout: null,
                tile_size: [800, 600],
                window_size: [800, 600],
                tile_pos_in_workspace_view: [10.5, 20],
                window_offset_in_tile: [0, 0]
            }
        });
        const rows = W.rows(w, workspaces, null);
        compare(value(rows, "Workspace"), "1 (id 1)");
        compare(value(rows, "Position"), "floating");
        compare(value(rows, "Tile position"), "11, 20");
        compare(value(rows, "Executable"), undefined);
    }

    function test_rowsMissingFields() {
        const rows = W.rows({
            id: 9,
            title: "x"
        }, [], null);
        compare(value(rows, "Window ID"), "9");
        compare(value(rows, "PID"), undefined);
        compare(value(rows, "Workspace"), undefined);
        compare(value(rows, "Window size"), undefined);
    }

    function test_asText() {
        compare(W.asText([
            {
                label: "Title",
                value: "a"
            },
            {
                label: "PID",
                value: "1"
            }
        ]), "Title: a\nPID:   1");
    }
}
