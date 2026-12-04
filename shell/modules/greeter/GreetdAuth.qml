import QtQuick
import Quickshell
import Quickshell.Services.Greetd
import "../../components/auth.js" as A

// Greeter auth adapter (spec §8.11): Greetd createSession(user) → respond →
// readyToLaunch → launch(argv, env) → quit the greeter's niri. `mock` (Greetd
// unavailable or NEOSHELL_GREETER_MOCK=1) accepts the password `test` and logs
// the launch instead of running anything.
// Same interface as PamAuth/PolkitAuth: auth, start(), submit(text), cancel().
Scope {
    id: root

    property string user: ""
    readonly property bool mock: Quickshell.env("NEOSHELL_GREETER_MOCK") === "1" || !Greetd.available
    property var auth: A.initial()
    // Set before submit; used once greetd is ready to launch.
    property var command: []
    property var environment: []

    signal launched

    function start(): void {
        retry.stop();
        if (!mock && Greetd.state !== GreetdState.Inactive)
            Greetd.cancelSession();
        auth = A.begin(auth);
        if (user === "") {
            auth = A.error(auth, "No user");
            return;
        }
        if (mock)
            auth = A.prompt(auth, "Password", false);
        else
            Greetd.createSession(user);
    }

    function submit(text: string): void {
        if (!A.canSubmit(auth))
            return;
        auth = A.submit(auth);
        if (mock) {
            mockCheck.text = text;
            mockCheck.restart();
        } else {
            Greetd.respond(text);
        }
    }

    function cancel(): void {
        retry.stop();
        mockCheck.stop();
        if (!mock && Greetd.state !== GreetdState.Inactive)
            Greetd.cancelSession();
        auth = A.initial();
    }

    function ready(): void {
        auth = A.succeed(auth);
        if (command.length === 0) {
            auth = A.fail(auth, "No session selected");
            return;
        }
        if (mock) {
            console.info("neoshell greeter (mock): would launch " + JSON.stringify(command) + " env " + JSON.stringify(environment));
            console.info("neoshell greeter (mock): would run [\"niri\",\"msg\",\"action\",\"quit\",\"--skip-confirmation\"]");
            launched();
            return;
        }
        Greetd.launch(command, environment, false);
    }

    function failed(message: string): void {
        auth = A.fail(auth, message);
        retry.restart();
    }

    Connections {
        target: root.mock ? null : Greetd

        function onAuthMessage(message: string, error: bool, responseRequired: bool, echoResponse: bool): void {
            root.auth = A.onMessage(root.auth, message, error, responseRequired, echoResponse);
        }
        function onAuthFailure(message: string): void {
            root.failed(message);
        }
        function onReadyToLaunch(): void {
            root.ready();
        }
        function onLaunched(): void {
            root.launched();
            // greetd starts the session once the greeter (this niri) exits.
            Quickshell.execDetached(["niri", "msg", "action", "quit", "--skip-confirmation"]);
        }
        function onError(error: string): void {
            root.failed("greetd: " + error);
        }
    }

    Timer {
        id: retry

        interval: 300
        onTriggered: root.start()
    }

    Timer {
        id: mockCheck

        property string text: ""

        interval: 400
        onTriggered: {
            if (text === "test")
                root.ready();
            else
                root.failed("");
        }
    }
}
