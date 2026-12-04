import QtQuick
import "auth.js" as A

// Polkit auth adapter: drives an auth.js state from an AuthFlow (Quickshell
// PolkitAgent.flow) or any object of the same shape (tests use a mock):
//   message, actionId, identities, selectedIdentity, isResponseRequired,
//   inputPrompt, responseVisible, supplementaryMessage, supplementaryIsError,
//   isCompleted, isSuccessful, isCancelled, failed;
//   submit(text), cancelAuthenticationRequest();
//   signals authenticationFailed, authenticationSucceeded, ...
// Same interface as PamAuth/GreetdAuth: auth, submit(text), cancel().
QtObject {
    id: root

    property var flow: null
    property var auth: A.initial()

    function sync(): void {
        if (!flow) {
            auth = A.initial();
            return;
        }
        let s = auth;
        if (flow.supplementaryMessage)
            s = flow.supplementaryIsError ? A.error(s, flow.supplementaryMessage) : A.info(s, flow.supplementaryMessage);
        if (flow.isSuccessful)
            s = A.succeed(s);
        else if (flow.isResponseRequired)
            s = A.prompt(s, flow.inputPrompt, flow.responseVisible);
        auth = s;
    }

    function submit(text: string): void {
        if (!flow || !A.canSubmit(auth))
            return;
        auth = A.submit(auth);
        flow.submit(text);
    }

    function cancel(): void {
        if (flow && !flow.isCompleted)
            flow.cancelAuthenticationRequest();
    }

    function selectIdentity(delta: int): void {
        if (!flow || !flow.identities || flow.identities.length < 2)
            return;
        const ids = flow.identities;
        const i = Math.max(0, ids.indexOf(flow.selectedIdentity));
        flow.selectedIdentity = ids[((i + delta) % ids.length + ids.length) % ids.length];
    }

    onFlowChanged: {
        auth = A.begin(A.initial());
        sync();
    }

    property Connections conn: Connections {
        target: root.flow
        ignoreUnknownSignals: true

        function onIsResponseRequiredChanged(): void {
            root.sync();
        }
        function onInputPromptChanged(): void {
            root.sync();
        }
        function onSupplementaryMessageChanged(): void {
            root.sync();
        }
        function onIsSuccessfulChanged(): void {
            root.sync();
        }
        function onAuthenticationFailed(): void {
            root.auth = A.fail(root.auth, root.flow && root.flow.supplementaryIsError ? root.flow.supplementaryMessage : "");
            // polkit restarts the conversation and asks again.
            Qt.callLater(() => {
                if (root.flow && root.flow.isResponseRequired)
                    root.auth = A.prompt(root.auth, root.flow.inputPrompt, root.flow.responseVisible);
            });
        }
    }
}
