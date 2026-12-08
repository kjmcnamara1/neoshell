import QtQuick
import QtTest
import "../../shell/modules/powermenu/powermenu.js" as P

TestCase {
    name: "PowerMenu"

    readonly property var hold: ["logout", "reboot", "poweroff"]

    function ids(list) {
        return list.map(a => a.id);
    }

    function test_actions_filters_and_orders() {
        compare(ids(P.actions(["reboot", "nope", "lock", "reboot"])), ["reboot", "lock"]);
        compare(P.actions(undefined).length, 0);
    }

    function test_initial_default() {
        const list = P.actions(["lock", "suspend", "reboot"]);
        compare(P.initial(list, "suspend").index, 1);
        compare(P.initial(list, "missing").index, 0);
        compare(P.initial(list, "suspend").holding, "");
    }

    function test_move_wraps() {
        const list = P.actions(["lock", "suspend", "reboot"]);
        let s = P.initial(list, "lock");
        s = P.move(s, list, -1);
        compare(s.index, 2);
        s = P.move(s, list, 4);
        compare(s.index, 0);
        compare(P.move(s, [], 1), s);
    }

    function test_plain_action_runs_on_press() {
        const list = P.actions(["lock", "reboot"]);
        const r = P.press(P.initial(list, "lock"), list, 0, hold);
        compare(r.run.argv, ["loginctl", "lock-session"]);
        compare(r.state.holding, "");
    }

    function test_hold_runs_on_complete() {
        const list = P.actions(["lock", "reboot"]);
        let r = P.press(P.initial(list, "lock"), list, 1, hold);
        compare(r.run, null);
        compare(r.state, {
            index: 1,
            holding: "reboot"
        });
        r = P.complete(r.state, list);
        compare(r.run.argv, ["systemctl", "reboot"]);
        compare(r.state.holding, "");
    }

    function test_release_cancels() {
        const list = P.actions(["lock", "reboot"]);
        let r = P.pressId(P.initial(list, "lock"), list, "reboot", hold);
        const s = P.release(r.state);
        compare(s, {
            index: 1,
            holding: ""
        });
        compare(P.complete(s, list).run, null);
    }

    function test_move_cancels_hold() {
        const list = P.actions(["lock", "reboot"]);
        let r = P.pressId(P.initial(list, "lock"), list, "reboot", hold);
        let s = P.move(r.state, list, 2);
        compare(s.holding, "");
        compare(P.complete(s, list).run, null);
        // Hovering the held tile keeps the hold.
        compare(P.jump(r.state, list, 1).holding, "reboot");
    }

    function test_press_unknown() {
        const list = P.actions(["lock"]);
        const s = P.initial(list, "lock");
        compare(P.pressId(s, list, "hibernate", hold).run, null);
        compare(P.pressId(s, list, "hibernate", hold).state, s);
        compare(P.press(s, list, 3, hold).run, null);
    }

    function test_no_hold_list_runs_everything() {
        const list = P.actions(["poweroff"]);
        compare(P.pressId(P.initial(list, ""), list, "poweroff", []).run.id, "poweroff");
    }
}
