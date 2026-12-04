import QtQuick
import QtTest
import "../../shell/components"
import "../../shell/modules/polkit"

// PolkitAuth driven by an AuthFlow-shaped mock (no polkit agent is registered).
TestCase {
    id: tc

    name: "Polkit"

    Component {
        id: flowC

        MockAuthFlow {}
    }

    Component {
        id: adapterC

        PolkitAuth {}
    }

    function make() {
        const flow = createTemporaryObject(flowC, tc);
        const a = createTemporaryObject(adapterC, tc, {
            flow: flow
        });
        return {
            flow: flow,
            a: a
        };
    }

    function test_promptsFromFlow() {
        const t = make();
        compare(t.a.auth.phase, "prompting");
        compare(t.a.auth.prompt, "Password");
        verify(!t.a.auth.echo);
    }

    function test_failThenReprompt() {
        const t = make();
        t.a.submit("wrong");
        compare(t.a.auth.phase, "submitting");
        compare(t.flow.responses, ["wrong"]);
        // double submit while busy is ignored
        t.a.submit("again");
        compare(t.flow.responses, ["wrong"]);
        tryVerify(() => t.a.auth.failures === 1);
        tryVerify(() => t.a.auth.phase === "prompting");
        compare(t.a.auth.message, "Sorry, that didn't work");
        verify(t.a.auth.isError);
    }

    function test_success() {
        const t = make();
        t.a.submit("test");
        tryVerify(() => t.a.auth.phase === "succeeded");
        verify(t.flow.isCompleted);
        verify(t.flow.isSuccessful);
    }

    function test_cancel() {
        const t = make();
        t.a.cancel();
        verify(t.flow.isCancelled);
        verify(t.flow.isCompleted);
        // cancelling a finished flow does nothing
        t.a.cancel();
    }

    function test_identityCycle() {
        const t = make();
        compare(t.flow.selectedIdentity.displayName, "kjm");
        t.a.selectIdentity(1);
        compare(t.flow.selectedIdentity.displayName, "root");
        t.a.selectIdentity(1);
        compare(t.flow.selectedIdentity.displayName, "kjm");
        t.a.selectIdentity(-1);
        compare(t.flow.selectedIdentity.displayName, "root");
    }

    function test_noFlow() {
        const a = createTemporaryObject(adapterC, tc);
        compare(a.auth.phase, "idle");
        a.submit("x");
        a.cancel();
        a.selectIdentity(1);
        compare(a.auth.phase, "idle");
    }
}
