import QtQuick
import QtTest
import "../../shell/services/niri.js" as N
import "../../shell/services/umbriel.js" as U
import "../../shell/modules/screenshot/screenshot.js" as S
import "../../shell/modules/launcher/providers/keys.js" as K
import "../../shell/modules/outputs/outputsedit.js" as E

TestCase {
    name: "Umbriel"

    // `umbriel subscribe` lines (umbriel 1.0.0), trimmed.
    readonly property var workspaces: JSON.parse('{"event":"workspaces","data":[' + '{"active":false,"focused":false,"focused_window":"","id":"ws-7","index":2,"name":"2","named":false,"output":"DP-1","urgent":false},' + '{"active":true,"focused":true,"focused_window":"aa","id":"ws-1","index":1,"name":"web","named":true,"output":"DP-1","urgent":false},' + '{"active":true,"focused":false,"focused_window":"bb","id":"ws-2","index":1,"name":"1","named":false,"output":"DP-2","urgent":true}]}')
    // bb is focused within ws-2 but not the seat's focus (active:false).
    readonly property var windows: JSON.parse('{"event":"windows","data":[' + '{"active":true,"focused":true,"app_id":"brave","title":"Brave","id":"aa","pid":7,"workspace":"ws-1","output":"DP-1","floating":false,"column":0,"row":0,"urgent":false,"visible":true,"x":19,"y":1099,"w":2522,"h":1402,"scratchpad":""},' + '{"active":false,"focused":true,"app_id":"ghostty","title":"term","id":"bb","pid":8,"workspace":"ws-2","output":"DP-2","floating":true,"column":0,"row":0,"urgent":true,"visible":true,"x":5000,"y":1200,"w":400,"h":300,"scratchpad":""}]}')

    function test_workspaces() {
        const s = U.reduce(N.empty(), workspaces);
        compare(s.focusedOutput, "DP-1");
        compare(s.workspaces.map(w => w.id), ["ws-1", "ws-7", "ws-2"]);
        compare(s.workspaces[0], {
            id: "ws-1",
            idx: 1,
            name: "web",
            output: "DP-1",
            is_active: true,
            is_focused: true,
            is_urgent: false,
            active_window_id: "aa"
        });
        compare(s.workspaces[1].name, null); // unnamed: the bar shows idx
        compare(N.neighbourWorkspace(s, "DP-1", 1).id, "ws-7");
    }

    function test_windows() {
        const s = U.reduce(U.reduce(N.empty(), workspaces), windows);
        compare(N.focusedWindow(s).id, "aa");
        compare(s.windows[1].is_focused, false);
        compare(s.windows[1].is_floating, true);
        compare(s.windows[0].layout.pos_in_scrolling_layout, [1, 1]);
        compare(N.outputWorkspaces(s, "DP-2")[0].urgent, true);
        compare(N.outputApps(s, "DP-1").map(a => a.app_id), ["brave"]);
    }

    function test_keyboardAndUnknown() {
        const s = U.reduce(N.empty(), {
            event: "keyboard_layout",
            data: {
                current_index: 1,
                names: ["English (US)", "German"]
            }
        });
        compare(N.currentLayout(s), "German");
        const o = U.reduce(s, {
            event: "overview",
            data: {
                open: true,
                mode: "workspaces"
            }
        });
        compare(o.overviewOpen, true);
        compare(N.empty().overviewOpen, false);
        compare(U.submapTransition(true, true, false), ["submap", "overview"]);
        compare(U.submapTransition(true, true, true), null);
        compare(U.submapTransition(false, true, true), ["submap", "reset"]);
        compare(U.submapTransition(false, true, false), null);
        compare(U.submapTransition(true, false, false), null);
        compare(U.submapTransition(true, false, true), ["submap", "reset"]);
        compare(U.reduce(s, {
            event: "theme",
            data: {}
        }), s);
    }

    function test_rectsClippedToOutput() {
        const s = U.reduce(N.empty(), windows);
        const outs = [
            {
                name: "DP-1",
                x: 0,
                y: 1080,
                width: 2560,
                height: 1440
            },
            {
                name: "DP-2",
                x: 2560,
                y: 1080,
                width: 2560,
                height: 1440
            }
        ];
        const r = S.umbrielRects(s.windows, outs);
        compare(r.map(x => x.id), ["bb", "aa"]); // floating first
        compare([r[0].x, r[0].width], [5000, 120]); // cut at DP-2's right edge
        compare(r[1], {
            id: "aa",
            x: 19,
            y: 1099,
            width: 2522,
            height: 1402,
            floating: false
        });
    }

    function test_binds() {
        const b = K.umbrielBinds({
            "Mod+Q": "window-close",
            "Mod+1": "workspace-switch --index 1",
            "Mod+T": {
                action: "spawn ghostty -e htop",
                repeat: false
            }
        });
        compare(b.map(x => x.argv), [["umbriel", "msg", "window-close"], ["umbriel", "msg", "workspace-switch", "--index", "1"], ["sh", "-c", "ghostty -e htop"]]);
        compare(b[2].title, "spawn ghostty -e htop");
    }

    function test_previewOverrides() {
        const from = [
            {
                id: "Dell X 1",
                enabled: true,
                mode: "3840x2160@59.997",
                scale: 1.5,
                position: [0, 0]
            }
        ];
        const to = E.scale(E.move(from, 0, 10, 0, {}, false), 0, 1);
        const cmds = E.previewCommands(from, to, {
            "Dell X 1": "DP-1"
        }, "", {
            "Dell X 1": "Dell X 1"
        });
        compare(cmds, [["umbriel", "config", "set", 'output."Dell X 1".scale', "1.75"], ["umbriel", "config", "set", 'output."Dell X 1".position', "[10, 0]"]]);
        compare(E.unsetKeys(cmds.concat(cmds)), cmds.map(c => c[3]));
        compare(E.umbrielSet("D", ["scale", "2"])[4], "2.0");
        compare(E.umbrielSet("D", ["off"]).slice(3), ['output."D".enabled', "false"]);
        compare(E.umbrielSet("D", ["mode", "1920x1080@60.000"])[4], '"1920x1080@60.000"');
        compare(E.umbrielSet("D", ["position", "set", "--", "-5", "0"])[4], "[-5, 0]");
    }

    // Two identical monitors share an identity: the one holding it is keyed by
    // connector, so turning it off can't switch off its twin.
    function test_previewSharedIdentity() {
        const from = [
            {
                id: "Acer S 1",
                enabled: true
            },
            {
                id: "HDMI-A-1",
                enabled: true
            }
        ];
        const off = id => from.map(o => Object.assign({}, o, o.id === id ? {
                    enabled: false
                } : {}));
        const conn = {
            "Acer S 1": "DP-3",
            "HDMI-A-1": "HDMI-A-1"
        };
        const keys = {
            "Acer S 1": "DP-3",
            "HDMI-A-1": "HDMI-A-1"
        };
        compare(E.previewCommands(from, off("Acer S 1"), conn, "", keys), [["umbriel", "config", "set", 'output."DP-3".enabled', "false"]]);
        compare(E.previewCommands(from, off("HDMI-A-1"), conn, "", keys), [["umbriel", "config", "set", 'output."HDMI-A-1".enabled', "false"]]);
    }
}
