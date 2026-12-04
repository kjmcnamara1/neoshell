import QtQuick
import Quickshell
import Quickshell.Services.Pam
import "auth.js" as A

// Lockscreen auth adapter: PamContext (config `config` in `configDirectory`)
// driving an auth.js state for AuthCard. `mock` skips PAM and accepts the
// password `test` (NEOSHELL_AUTH_MOCK=1, nested dev only).
// Interface shared with GreetdAuth/PolkitAuth: auth, start(), submit(text),
// cancel(), succeeded().
Scope {
    id: root

    property string config: "neoshell"
    property string configDirectory: "/etc/pam.d"
    property bool mock: false
    property var auth: A.initial()

    signal succeeded

    function start(): void {
        auth = A.begin(auth);
        if (mock) {
            auth = A.prompt(auth, "Password", false);
            return;
        }
        if (pam.active)
            pam.abort();
        if (!pam.start()) {
            auth = A.fail(auth, "PAM could not start (" + configDirectory + "/" + config + ")");
            retry.restart();
        }
    }

    function submit(text: string): void {
        if (!A.canSubmit(auth))
            return;
        auth = A.submit(auth);
        if (mock) {
            mockCheck.text = text;
            mockCheck.restart();
            return;
        }
        pam.respond(text);
    }

    function cancel(): void {
        retry.stop();
        mockCheck.stop();
        if (pam.active)
            pam.abort();
        auth = A.initial();
    }

    function finish(ok: bool, message: string): void {
        if (ok) {
            auth = A.succeed(auth);
            succeeded();
        } else {
            auth = A.fail(auth, message);
            retry.restart();
        }
    }

    PamContext {
        id: pam

        config: root.config
        configDirectory: root.configDirectory
        onPamMessage: root.auth = A.onMessage(root.auth, message, messageIsError, responseRequired, responseVisible)
        onCompleted: result => root.finish(result === PamResult.Success, result === PamResult.MaxTries ? "Too many attempts" : "")
        onError: error => root.finish(false, "PAM error: " + PamError.toString(error))
    }

    // Restart the conversation after a failure (PAM sessions end on failure).
    Timer {
        id: retry

        interval: 250
        onTriggered: root.start()
    }

    Timer {
        id: mockCheck

        property string text: ""

        interval: 400
        onTriggered: root.finish(text === "test", "")
    }
}
