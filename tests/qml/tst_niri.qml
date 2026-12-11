import QtQuick
import QtTest
import "../../shell/services/niri.js" as N

TestCase {
    name: "NiriReducer"

    // Event lines shaped like `niri msg --json event-stream` output (niri 26.04),
    // trimmed to two outputs.
    readonly property var workspacesChanged: JSON.parse('{"WorkspacesChanged":{"workspaces":[' + '{"id":12,"idx":2,"name":null,"output":"DP-2","is_urgent":false,"is_active":false,"is_focused":false,"active_window_id":null},' + '{"id":11,"idx":1,"name":"web","output":"DP-2","is_urgent":false,"is_active":true,"is_focused":true,"active_window_id":101},' + '{"id":21,"idx":1,"name":null,"output":"HDMI-A-1","is_urgent":false,"is_active":true,"is_focused":false,"active_window_id":201},' + '{"id":22,"idx":2,"name":null,"output":"HDMI-A-1","is_urgent":false,"is_active":false,"is_focused":false,"active_window_id":null}]}}')
    readonly property var windowsChanged: JSON.parse('{"WindowsChanged":{"windows":[' + '{"id":101,"title":"Brave","app_id":"brave","pid":1,"workspace_id":11,"is_focused":true,"is_floating":false,"is_urgent":false,"layout":{}},' + '{"id":201,"title":"term","app_id":"ghostty","pid":2,"workspace_id":21,"is_focused":false,"is_floating":false,"is_urgent":false,"layout":{}}]}}')

    function seeded() {
        return N.reduce(N.reduce(N.empty(), workspacesChanged), windowsChanged);
    }

    function ws(state, id) {
        return state.workspaces.find(w => w.id === id);
    }

    function test_workspacesChanged() {
        const s = N.reduce(N.empty(), workspacesChanged);
        compare(s.focusedOutput, "DP-2");
        compare(s.workspaces.map(w => w.id), [11, 12, 21, 22]);
        compare(ws(s, 11), {
            id: 11,
            idx: 1,
            name: "web",
            output: "DP-2",
            is_active: true,
            is_focused: true,
            is_urgent: false,
            active_window_id: 101
        });
    }

    function test_windowsChanged() {
        const s = seeded();
        compare(s.windows.length, 2);
        compare(s.windows[0], {
            id: 101,
            title: "Brave",
            app_id: "brave",
            workspace_id: 11,
            is_focused: true,
            is_urgent: false,
            is_floating: false,
            pos: null
        });
        compare(N.focusedWindow(s).id, 101);
    }

    function test_outputApps() {
        const win = (id, app, ws, pos, extra) => Object.assign({
                id: id,
                app_id: app,
                workspace_id: ws,
                layout: {
                    pos_in_scrolling_layout: pos
                }
            }, extra || {});
        let s = N.reduce(N.empty(), {
            WorkspacesChanged: {
                workspaces: [
                    {
                        id: 2,
                        idx: 2,
                        output: "A",
                        is_active: false
                    },
                    {
                        id: 1,
                        idx: 1,
                        output: "A",
                        is_active: true
                    },
                    {
                        id: 3,
                        idx: 1,
                        output: "B",
                        is_active: true
                    }
                ]
            }
        });
        s = N.reduce(s, {
            WindowsChanged: {
                windows: [win(10, "term", 1, [2, 1]), win(11, "web", 1, [1, 1]), win(12, "term", 1, [2, 2], {
                        is_focused: true
                    }), win(13, "float", 1, null), win(14, "float", 2, [1, 1], {
                        is_urgent: true
                    }), win(15, "web", 2, [2, 1]), win(16, "other", 3, [1, 1])]
            }
        });
        const apps = N.outputApps(s, "A");
        compare(apps.map(a => a.app_id), ["web", "term", "float"]);
        compare(apps.map(a => a.count), [1, 2, 1]);
        compare(apps[1].ids, [10, 12]);
        compare(apps[1].focused, true);
        compare(apps[2].ids, [13]);
        compare(apps[2].urgent, false);
        compare(N.outputApps(s, "B").map(a => a.app_id), ["other"]);
        compare(N.outputApps(s, "C"), []);
        // switching the active workspace on A shows only that workspace's windows
        const s2 = N.reduce(s, {
            WorkspaceActivated: {
                id: 2,
                focused: true
            }
        });
        const apps2 = N.outputApps(s2, "A");
        compare(apps2.map(a => a.app_id), ["float", "web"]);
        compare(apps2[0].ids, [14]);
        compare(apps2[0].urgent, true);
    }

    function test_windowLayoutsChanged() {
        let s = N.reduce(N.empty(), JSON.parse('{"WindowsChanged":{"windows":[{"id":1,"app_id":"a","workspace_id":1,"layout":{"pos_in_scrolling_layout":[2,1]}}]}}'));
        compare(s.windows[0].pos, [2, 1]);
        s = N.reduce(s, JSON.parse('{"WindowLayoutsChanged":{"changes":[[1,{"pos_in_scrolling_layout":[1,1]}],[9,{}]]}}'));
        compare(s.windows[0].pos, [1, 1]);
        s = N.reduce(s, JSON.parse('{"WindowLayoutsChanged":{"changes":[[1,{"pos_in_scrolling_layout":null}]]}}'));
        compare(s.windows[0].pos, null);
    }

    function test_activateOtherOutputFocuses() {
        const s = N.reduce(seeded(), {
            WorkspaceActivated: {
                id: 22,
                focused: true
            }
        });
        compare(s.focusedOutput, "HDMI-A-1");
        compare(ws(s, 22).is_active, true);
        compare(ws(s, 21).is_active, false);
        // the other output keeps its active workspace, loses focus
        compare(ws(s, 11).is_active, true);
        compare(ws(s, 11).is_focused, false);
        compare(ws(s, 22).is_focused, true);
    }

    function test_activateUnfocused() {
        const s = N.reduce(seeded(), {
            WorkspaceActivated: {
                id: 22,
                focused: false
            }
        });
        compare(s.focusedOutput, "DP-2");
        compare(ws(s, 22).is_active, true);
        compare(ws(s, 21).is_active, false);
        compare(ws(s, 11).is_focused, true);
    }

    function test_activateUnknownIgnored() {
        const before = seeded();
        compare(N.reduce(before, {
            WorkspaceActivated: {
                id: 999,
                focused: true
            }
        }), before);
    }

    function test_activeWindowChanged() {
        const s = N.reduce(seeded(), {
            WorkspaceActiveWindowChanged: {
                workspace_id: 21,
                active_window_id: null
            }
        });
        compare(ws(s, 21).active_window_id, null);
        compare(ws(s, 11).active_window_id, 101);
    }

    function test_windowOpenedTakesFocus() {
        const s = N.reduce(seeded(), {
            WindowOpenedOrChanged: {
                window: {
                    id: 300,
                    title: "new",
                    app_id: "foot",
                    workspace_id: 12,
                    is_focused: true,
                    is_urgent: false
                }
            }
        });
        compare(s.windows.map(w => w.id), [101, 201, 300]);
        compare(N.focusedWindow(s).id, 300);
        compare(s.windows.filter(w => w.is_focused).length, 1);
    }

    function test_windowChangedKeepsOrder() {
        const s = N.reduce(seeded(), {
            WindowOpenedOrChanged: {
                window: {
                    id: 101,
                    title: "Brave — new tab",
                    app_id: "brave",
                    workspace_id: 11,
                    is_focused: true,
                    is_urgent: false
                }
            }
        });
        compare(s.windows.map(w => w.id), [101, 201]);
        compare(N.focusedWindow(s).title, "Brave — new tab");
    }

    function test_windowClosed() {
        const s = N.reduce(seeded(), {
            WindowClosed: {
                id: 101
            }
        });
        compare(s.windows.map(w => w.id), [201]);
        compare(N.focusedWindow(s), null);
    }

    function test_focusChanged() {
        let s = N.reduce(seeded(), {
            WindowFocusChanged: {
                id: 201
            }
        });
        compare(N.focusedWindow(s).id, 201);
        s = N.reduce(s, {
            WindowFocusChanged: {
                id: null
            }
        });
        compare(N.focusedWindow(s), null);
    }

    function test_urgency() {
        let s = N.reduce(seeded(), {
            WindowUrgencyChanged: {
                id: 201,
                urgent: true
            }
        });
        compare(N.outputWorkspaces(s, "HDMI-A-1").map(w => w.urgent), [true, false]);
        s = N.reduce(s, {
            WorkspaceUrgencyChanged: {
                id: 12,
                urgent: true
            }
        });
        compare(N.outputWorkspaces(s, "DP-2").map(w => w.urgent), [false, true]);
    }

    function test_outputWorkspaces() {
        const list = N.outputWorkspaces(seeded(), "DP-2");
        compare(list.map(w => [w.idx, w.occupied]), [[1, true], [2, false]]);
        compare(N.outputWorkspaces(seeded(), "nope"), []);
    }

    function test_overview() {
        const s = N.reduce(N.empty(), {
            OverviewOpenedOrClosed: {
                is_open: true
            }
        });
        compare(s.overviewOpen, true);
        compare(N.reduce(s, {
            OverviewOpenedOrClosed: {
                is_open: false
            }
        }).overviewOpen, false);
    }

    function test_neighbourWorkspace() {
        const s = seeded();
        compare(N.neighbourWorkspace(s, "DP-2", 1).id, 12);
        compare(N.neighbourWorkspace(s, "DP-2", -1), null);
        compare(N.neighbourWorkspace(s, "HDMI-A-1", 1).id, 22);
        compare(N.neighbourWorkspace(s, "nope", 1), null);
    }

    function test_unknownEventIsNoop() {
        const before = seeded();
        compare(N.reduce(before, {
            KeyboardLayoutsChanged: {}
        }), before);
        compare(N.reduce(before, null), before);
    }

    function test_inputNotMutated() {
        const before = seeded();
        const snapshot = JSON.stringify(before);
        N.reduce(before, {
            WindowFocusChanged: {
                id: 201
            }
        });
        N.reduce(before, {
            WorkspaceActivated: {
                id: 22,
                focused: true
            }
        });
        compare(JSON.stringify(before), snapshot);
    }

    function test_keyboardLayouts() {
        let s = N.reduce(N.empty(), {
            KeyboardLayoutsChanged: {
                keyboard_layouts: {
                    names: ["English (US)", "German"],
                    current_idx: 0
                }
            }
        });
        compare(N.currentLayout(s), "English (US)");
        s = N.reduce(s, {
            KeyboardLayoutSwitched: {
                idx: 1
            }
        });
        compare(N.currentLayout(s), "German");
        compare(N.currentLayout(N.empty()), "");
    }
}
