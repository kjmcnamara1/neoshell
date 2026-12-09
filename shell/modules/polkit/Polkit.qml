pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import Quickshell.Wayland
import qs.components
import qs.services
import qs.theme

// Polkit authentication agent (spec §8.7): a glass modal on the focused screen
// with the request message, the action id (collapsed; l/Enter expands), an
// identity picker when there is more than one (h/l), and the AuthCard. j/k move
// between rows in NORMAL; Esc in NORMAL cancels the request.
// The real PolkitAgent is only created when this module is enabled and no mock
// is set: NEOSHELL_POLKIT_MOCK=1 (or NEOSHELL_AUTH_MOCK=1) never registers an
// agent; `nsh polkit mock` then opens a MockAuthFlow (password `test`).
Scope {
    id: root

    readonly property bool mock: Quickshell.env("NEOSHELL_POLKIT_MOCK") === "1" || Quickshell.env("NEOSHELL_AUTH_MOCK") === "1"
    property var mockFlow: null
    readonly property var flow: mock ? mockFlow : (agentLoader.item ? agentLoader.item.flow : null) // qmllint disable missing-property
    readonly property bool open: flow !== null && !flow.isCompleted
    readonly property var identities: flow && flow.identities ? Array.from(flow.identities) : []
    readonly property var rows: identities.length > 1 ? ["details", "identity", "password"] : ["details", "password"]
    property int row: rows.length - 1
    property bool expanded: false

    function handleNormal(name: string): void {
        const r = rows[row];
        if (name === "down" || name === "up")
            row = Math.max(0, Math.min(rows.length - 1, row + (name === "down" ? 1 : -1)));
        else if ((name === "right" || name === "activate") && r === "details")
            expanded = !expanded || name === "right";
        else if (name === "left" && r === "details")
            expanded = false;
        else if ((name === "left" || name === "right") && r === "identity")
            adapter.selectIdentity(name === "right" ? 1 : -1);
        else if (name === "activate" && r !== "password")
            vimNav.mode = "insert"; // password row: AuthCard submits (or starts typing)
    }

    onFlowChanged: {
        row = rows.length - 1;
        expanded = false;
        vimNav.mode = "insert";
    }

    Loader {
        id: agentLoader

        active: !root.mock

        sourceComponent: PolkitAgent {}
    }

    Component {
        id: mockComponent

        MockAuthFlow {}
    }

    PolkitAuth {
        id: adapter

        flow: root.open ? root.flow : null
    }

    VimNav {
        id: vimNav

        hasInput: true
        mode: "insert"
        onAction: (name, count) => {
            if (mode === "normal")
                root.handleNormal(name);
        }
        onCloseRequested: adapter.cancel()
    }

    GlassLoader {
        open: root.open

        GlassWindow {
            id: win

            module: "polkit"
            glass: card
            screen: Compositor.focusedScreen()
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            // Dim the screen behind the modal.
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.35)
            }

            Item {
                id: keySink

                anchors.fill: parent
                focus: true
                Keys.onPressed: event => vimNav.handle(event)

                Connections {
                    target: vimNav

                    function onModeChanged(): void {
                        if (vimNav.mode === "insert")
                            card.input.forceActiveFocus();
                        else
                            keySink.forceActiveFocus();
                    }
                }

                AuthCard {
                    id: card

                    anchors.centerIn: parent
                    width: 440
                    nav: vimNav
                    auth: adapter.auth
                    showAvatar: false
                    userName: root.flow && root.flow.selectedIdentity ? root.flow.selectedIdentity.displayName : ""
                    fieldSelected: vimNav.mode === "normal" && root.rows[root.row] === "password"
                    submitLabel: "Authenticate"
                    onSubmitted: text => adapter.submit(text)
                    onFieldClicked: vimNav.mode = "insert"
                    onOskRequested: vimNav.mode = "insert"
                    rows: [
                        Text {
                            width: parent ? parent.width : 0
                            text: "Authentication required"
                            color: Theme.fg
                            horizontalAlignment: Text.AlignHCenter
                            font.bold: true
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize + 4
                        },
                        Text {
                            width: parent ? parent.width : 0
                            text: root.flow ? root.flow.message : ""
                            wrapMode: Text.Wrap
                            horizontalAlignment: Text.AlignHCenter
                            color: Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                        },
                        AuthPicker {
                            label: "action"
                            value: root.expanded ? (root.flow ? root.flow.actionId : "") : "details ›"
                            cycles: false
                            selected: vimNav.mode === "normal" && root.rows[root.row] === "details"
                        },
                        AuthPicker {
                            visible: root.identities.length > 1
                            label: "as"
                            value: card.userName
                            selected: vimNav.mode === "normal" && root.rows[root.row] === "identity"
                        }
                    ]
                }
            }
        }
    }

    IpcHandler {
        target: "polkit"

        // Opens a MockAuthFlow (mock mode only).
        function mock(): string {
            if (!root.mock)
                return "error: only with NEOSHELL_POLKIT_MOCK=1";
            root.mockFlow = mockComponent.createObject(root);
            return "ok";
        }
        function isOpen(): bool {
            return root.open;
        }
        function state(): string {
            return JSON.stringify(adapter.auth);
        }
    }
}
