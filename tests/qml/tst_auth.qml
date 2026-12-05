import QtQuick
import QtTest
import "../../shell/components/auth.js" as A
import "../../shell/components/authnav.js" as N

TestCase {
    name: "Auth"

    function test_initial() {
        const s = A.initial();
        compare(s.phase, "idle");
        compare(s.failures, 0);
        verify(!A.canSubmit(s));
    }

    function test_happyPath() {
        let s = A.begin(A.initial());
        compare(s.phase, "submitting");
        verify(!A.canSubmit(s));
        s = A.prompt(s, "Password: ", false);
        compare(s.phase, "prompting");
        compare(s.prompt, "Password");
        verify(A.canSubmit(s));
        s = A.submit(s);
        compare(s.phase, "submitting");
        s = A.succeed(s);
        compare(s.phase, "succeeded");
        compare(s.message, "");
    }

    function test_doubleSubmitIgnored() {
        const s = A.submit(A.prompt(A.begin(A.initial()), "Password:", false));
        compare(A.submit(s), s);
    }

    function test_failureKeepsMessageAcrossReprompt() {
        let s = A.submit(A.prompt(A.begin(A.initial()), "", false));
        s = A.fail(s, "");
        compare(s.phase, "failed");
        compare(s.message, "Wrong password, try again");
        verify(s.isError);
        compare(s.failures, 1);
        verify(!A.canSubmit(s));
        s = A.prompt(s, "Password:", false);
        compare(s.phase, "prompting");
        compare(s.message, "Wrong password, try again");
        verify(s.isError);
        // the next submit clears it
        s = A.submit(s);
        compare(s.message, "");
        s = A.fail(s, "Wrong password");
        compare(s.failures, 2);
        compare(s.message, "Wrong password (2 failed)");
        s = A.fail(A.submit(A.prompt(s, "", false)), "");
        compare(s.message, "Wrong password, try again (3 failed)");
    }

    function test_infoVsError() {
        let s = A.info(A.initial(), "Touch the key");
        compare(s.message, "Touch the key");
        verify(!s.isError);
        s = A.error(s, "Account locked");
        verify(s.isError);
        s = A.info(s, "ok");
        verify(!s.isError);
    }

    function test_onMessage() {
        let s = A.onMessage(A.begin(A.initial()), "Password: ", false, true, false);
        compare(s.phase, "prompting");
        compare(s.prompt, "Password");
        s = A.onMessage(s, "Your password expires soon", false, false, false);
        compare(s.phase, "prompting");
        compare(s.message, "Your password expires soon");
        s = A.onMessage(A.initial(), "login:", false, true, true);
        verify(s.echo);
        s = A.onMessage(A.initial(), "bad", true, false, false);
        verify(s.isError);
        compare(s.phase, "idle");
    }

    function test_succeededIsFinal() {
        const s = A.succeed(A.initial());
        compare(A.fail(s, "x"), s);
        compare(A.prompt(s, "x", false), s);
    }

    function test_capsFromKey() {
        compare(A.capsFromKey("A", false), true);
        compare(A.capsFromKey("a", false), false);
        compare(A.capsFromKey("A", true), false);
        compare(A.capsFromKey("a", true), true);
        compare(A.capsFromKey("1", false), null);
        compare(A.capsFromKey("", false), null);
        compare(A.capsFromKey("ab", false), null);
        compare(A.capsFromKey("É", false), true);
    }

    readonly property var greeterRows: ["user", "session", "password", "power"]
    readonly property var actions: ["suspend", "reboot", "poweroff"]

    function test_navMove() {
        let n = N.initial(greeterRows, "password");
        compare(n.row, 2);
        n = N.move(n, greeterRows, 5).nav;
        compare(n.row, 3);
        n = N.move(n, greeterRows, -9).nav;
        compare(n.row, 0);
        compare(N.initial(greeterRows, "nope").row, 0);
    }

    function test_navCycle() {
        const n = N.initial(greeterRows, "session");
        const r = N.change(n, greeterRows, -1, actions);
        compare(r.effect.type, "cycle");
        compare(r.effect.row, "session");
        compare(r.effect.delta, -1);
        compare(N.change(N.initial(greeterRows, "password"), greeterRows, 1, actions).effect, null);
    }

    function test_navPowerConfirm() {
        let n = N.initial(["password", "power"], "power");
        n = N.change(n, ["password", "power"], -1, actions).nav;
        compare(n.power, 2); // wraps to poweroff
        let r = N.activate(n, ["password", "power"], actions);
        compare(r.effect.type, "confirm");
        compare(r.effect.action, "poweroff");
        compare(r.nav.confirm, "poweroff");
        // h/l drops the pending confirm
        compare(N.change(r.nav, ["password", "power"], 1, actions).nav.confirm, "");
        // Esc drops it too
        const c = N.cancel(r.nav);
        verify(c.handled);
        compare(c.nav.confirm, "");
        verify(!N.cancel(c.nav).handled);
        r = N.activate(r.nav, ["password", "power"], actions);
        compare(r.effect.type, "power");
        compare(r.effect.action, "poweroff");
        compare(r.nav.confirm, "");
    }

    function test_navActivateRows() {
        compare(N.activate(N.initial(greeterRows, "user"), greeterRows, actions).effect, {
            type: "edit",
            row: "user"
        });
        compare(N.activate(N.initial(greeterRows, "session"), greeterRows, actions).effect.type, "menu");
        compare(N.activate(N.initial(greeterRows, "password"), greeterRows, actions).effect.type, "submit");
        const r = N.activate(N.initial(["x", "password"], "x"), ["x", "password"], actions);
        compare(r.effect.type, "insert");
        compare(r.nav.row, 1);
    }

    function test_navPoint() {
        let n = N.initial(greeterRows, "password");
        n = N.point(n, greeterRows, "user");
        compare(n.row, 0);
        n = N.point(n, greeterRows, "power", 1);
        compare([n.row, n.power], [3, 1]);
        n = N.activate(n, greeterRows, actions).nav;
        compare(n.confirm, "reboot");
        compare(N.point(n, greeterRows, "power", 1).confirm, "reboot", "same pill keeps its confirm");
        compare(N.point(n, greeterRows, "power", 2).confirm, "");
        compare(N.point(n, greeterRows, "nope"), n);
    }

    function test_powerArgv() {
        compare(N.powerArgv("suspend"), ["systemctl", "suspend"]);
        compare(N.powerArgv("poweroff"), ["systemctl", "poweroff"]);
        compare(N.powerArgv("rm"), []);
        compare(N.powerLabel("poweroff"), "Power off");
    }

    function test_failMessage() {
        compare(A.failMessage("", 1), "Wrong password, try again");
        compare(A.failMessage("Authentication failure", 3), "Wrong password, try again (3 failed)");
        compare(A.failMessage("Too many attempts", 4), "Too many failed attempts: the account is locked for a while");
        verify(A.failMessage("Your password has expired", 1).indexOf("expired") > 0);
        compare(A.failMessage("No session selected", 1), "No session selected");
        verify(A.emptyBlocked("", false));
        verify(!A.emptyBlocked("", true));
        verify(!A.emptyBlocked("x", false));
    }
}
