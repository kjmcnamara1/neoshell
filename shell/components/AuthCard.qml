pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import qs.theme
import "auth.js" as A

// The password card shared by lockscreen, greeter and polkit (spec §8.10):
// avatar, user name, extra rows (greeter pickers, polkit details), the password
// field, the message line, caps-lock + layout + mode indicators. It only draws an
// auth.js state (`auth`); the surface's adapter (PamAuth, GreetdAuth, PolkitAuth) owns
// the conversation. Enter in INSERT emits submitted(text). The field clears and
// the card shakes whenever `auth.failures` grows.
// Lint rule (tests/test_auth_lint.sh): no Process / mise-provided binaries here.
GlassPanel {
    id: root

    required property VimNavCore nav
    property var auth: A.initial()
    property string userName: ""
    // Absolute image paths tried in order (~/.face, ~/.face.icon); none
    // loading shows the user's initial instead.
    property var avatars: []
    property int avatarIndex: 0
    property bool showAvatar: true
    property string layout: ""
    // Highlights the field row while NORMAL-mode navigation sits on it.
    property bool fieldSelected: false
    // The surface's input is live (lock: focused screen; others: always).
    property bool active: true
    property bool capsLock: false
    // Extra rows above the field: `rows: [UserPicker {}, …]`.
    property alias rows: extra.data

    readonly property alias input: field
    readonly property bool busy: auth.phase === "submitting" || auth.phase === "succeeded"

    signal submitted(string text)

    onAvatarsChanged: avatarIndex = 0

    function submit(): void {
        if (!A.canSubmit(auth))
            return;
        submitted(field.text);
    }

    implicitWidth: 380
    implicitHeight: cardBody.implicitHeight + padding * 2
    padding: 24
    radius: Theme.radius + 6

    onAuthChanged: {
        if (auth.failures > shake.seen) {
            shake.seen = auth.failures;
            field.text = "";
            shake.restart();
        }
        if (auth.phase === "succeeded")
            field.text = "";
    }

    transform: Translate {
        id: shift
    }

    SequentialAnimation {
        id: shake

        property int seen: 0

        loops: 1
        NumberAnimation {
            target: shift
            property: "x"
            to: -14
            duration: Theme.dur(45)
        }
        NumberAnimation {
            target: shift
            property: "x"
            to: 12
            duration: Theme.dur(70)
        }
        NumberAnimation {
            target: shift
            property: "x"
            to: -8
            duration: Theme.dur(60)
        }
        NumberAnimation {
            target: shift
            property: "x"
            to: 4
            duration: Theme.dur(50)
        }
        NumberAnimation {
            target: shift
            property: "x"
            to: 0
            duration: Theme.dur(40)
        }
    }

    Connections {
        target: root.nav

        function onAction(name: string, count: int): void {
            if (name === "activate" && root.nav.mode === "insert" && field.activeFocus)
                root.submit();
        }
    }

    Column {
        id: cardBody

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 14

        Item {
            visible: root.showAvatar
            width: 96
            height: 96
            anchors.horizontalCenter: parent.horizontalCenter

            Rectangle {
                id: mask

                anchors.fill: parent
                radius: width / 2
                visible: false
                layer.enabled: true
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Qt.alpha(Theme.accent, 0.25)
                border.color: Qt.alpha(Theme.fg, 0.15)
                visible: face.status !== Image.Ready

                Text {
                    anchors.centerIn: parent
                    text: root.userName.charAt(0).toUpperCase()
                    color: Theme.fg
                    font.family: Theme.fontFamily
                    font.pixelSize: 40
                    font.bold: true
                }
            }

            Image {
                id: face

                anchors.fill: parent
                source: root.avatarIndex < root.avatars.length ? "file://" + root.avatars[root.avatarIndex] : ""
                sourceSize.width: 192
                sourceSize.height: 192
                fillMode: Image.PreserveAspectCrop
                visible: false
                asynchronous: true
                onStatusChanged: {
                    if (status === Image.Error && root.avatarIndex < root.avatars.length)
                        root.avatarIndex++;
                }
            }

            MultiEffect {
                anchors.fill: parent
                source: face
                visible: face.status === Image.Ready
                maskEnabled: true
                maskSource: mask
            }
        }

        Text {
            visible: root.userName !== "" && extra.children.length === 0
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.userName
            color: Theme.fg
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize + 4
            font.bold: true
        }

        Column {
            id: extra

            width: parent.width
            spacing: 6
            visible: children.length > 0
        }

        Rectangle {
            width: parent.width
            height: 40
            radius: height / 2
            color: Qt.alpha(Theme.bg, 0.45)
            border.width: field.activeFocus || root.fieldSelected ? 2 : 1
            border.color: root.auth.isError && field.text === "" ? Theme.urgent : (field.activeFocus || root.fieldSelected ? Theme.accent : Qt.alpha(Theme.fg, 0.12))

            VimTextField {
                id: field

                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                verticalAlignment: TextInput.AlignVCenter
                nav: root.nav
                focus: root.active && root.nav.mode === "insert"
                readOnly: root.busy
                echoMode: root.auth.echo ? TextInput.Normal : TextInput.Password
                passwordCharacter: "●"
                color: Theme.fg
                selectionColor: Theme.accent
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize + 1
                // Room between the password dots.
                font.letterSpacing: root.auth.echo ? 0 : 5
                onKeyEvent: event => {
                    const caps = A.capsFromKey(event.text, (event.modifiers & Qt.ShiftModifier) !== 0);
                    if (caps !== null)
                        root.capsLock = caps;
                    else if (event.key === Qt.Key_CapsLock)
                        root.capsLock = !root.capsLock;
                }
            }

            Text {
                anchors.fill: field
                verticalAlignment: Text.AlignVCenter
                visible: field.text === ""
                text: root.auth.phase === "submitting" ? "checking…" : root.auth.phase === "idle" ? "" : root.auth.prompt + "…"
                color: Theme.muted
                font.family: field.font.family
                font.pixelSize: field.font.pixelSize
            }
        }

        Text {
            width: parent.width
            height: Math.max(implicitHeight, Theme.fontSize + 4)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.auth.message
            color: root.auth.isError ? Theme.urgent : Theme.muted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 1
        }

        Item {
            width: parent.width
            height: badge.implicitHeight

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    visible: root.capsLock
                    width: capsText.implicitWidth + 12
                    height: capsText.implicitHeight + 6
                    radius: height / 2
                    color: Qt.alpha(Theme.warn, 0.25)
                    border.color: Theme.warn

                    Text {
                        id: capsText

                        anchors.centerIn: parent
                        text: "CAPS"
                        color: Theme.warn
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 3
                        font.bold: true
                    }
                }

                Text {
                    visible: root.layout !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: "⌨ " + root.layout
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize - 2
                }
            }

            ModeBadge {
                id: badge

                anchors.right: parent.right
                nav: root.nav
            }
        }
    }
}
