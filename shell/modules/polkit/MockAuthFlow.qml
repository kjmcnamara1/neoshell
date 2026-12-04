import QtQuick

// AuthFlow-shaped stand-in for tests and the nested mock (NEOSHELL_POLKIT_MOCK=1):
// password `test` succeeds, anything else fails and asks again.
QtObject {
    id: root

    property string message: "Authentication is needed to run `/usr/bin/true' as the super user"
    property string iconName: "dialog-password"
    property string actionId: "org.freedesktop.policykit.exec"
    property list<QtObject> identities: [
        QtObject {
            property string displayName: "kjm"
            property bool isGroup: false
        },
        QtObject {
            property string displayName: "root"
            property bool isGroup: false
        }
    ]
    property QtObject selectedIdentity: identities[0]
    property bool isResponseRequired: true
    property string inputPrompt: "Password: "
    property bool responseVisible: false
    property string supplementaryMessage: ""
    property bool supplementaryIsError: false
    property bool isCompleted: false
    property bool isSuccessful: false
    property bool isCancelled: false
    property bool failed: false
    // Submitted responses, newest last (tests read it).
    property var responses: []
    property string pending: ""

    signal authenticationSucceeded
    signal authenticationFailed
    signal authenticationRequestCancelled

    function submit(value: string): void {
        responses = responses.concat([value]);
        isResponseRequired = false;
        pending = value;
        check.restart();
    }

    function cancelAuthenticationRequest(): void {
        isCancelled = true;
        isCompleted = true;
        authenticationRequestCancelled();
    }

    property Timer check: Timer {
        interval: 50
        onTriggered: {
            if (root.pending === "test") {
                root.isSuccessful = true;
                root.isCompleted = true;
                root.authenticationSucceeded();
            } else {
                root.failed = true;
                root.supplementaryMessage = "Sorry, that didn't work";
                root.supplementaryIsError = true;
                root.authenticationFailed();
                root.isResponseRequired = true;
            }
        }
    }
}
