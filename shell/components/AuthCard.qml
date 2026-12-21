pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import qs.config
import qs.theme
import "auth.js" as A

// The password card shared by lockscreen, greeter and polkit (spec §8.10):
// avatar, user name, extra rows (greeter pickers, polkit details), the password
// field, the message line, caps-lock + layout + mode indicators. It only draws an
// auth.js state (`auth`); the surface's adapter (PamAuth, GreetdAuth, PolkitAuth) owns
// the conversation. Enter in INSERT (or the click-only submit button) emits
// submitted(text); an empty field is refused unless [auth] allowEmptyPassword.
// The field clears and the card shakes whenever `auth.failures` grows. The
// keyboard glyph inside the field opens the on-screen keyboard (`oskOpen`,
// drawn by AuthScreen). Hovering the field looks like selecting it.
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
    // false while another field (the greeter's user name) has the keyboard.
    property bool inputEnabled: true
    property string submitLabel: "Log in"
    property bool oskOpen: false
    property bool oskAvailable: false // set by AuthScreen, which draws the keyboard
    // What the on-screen keyboard types into (the surface may point it elsewhere).
    property var oskTarget: field
    property string hint: "" // local message (empty field), cleared by typing
    readonly property bool fieldHovered: fieldHover.hovered

    readonly property alias input: field
    readonly property bool busy: auth.phase === "submitting" || auth.phase === "succeeded"

    signal submitted(string text)
    signal fieldClicked
    signal oskRequested
    // On-screen ⏎ while it types into something other than the password field.
    signal oskEntered

    onAvatarsChanged: avatarIndex = 0

    function submit(): void {
        if (!A.canSubmit(auth))
            return;
        if (A.emptyBlocked(field.text, Config.get("auth.allowEmptyPassword", false))) {
            hint = "Type your password first";
            return;
        }
        submitted(field.text);
    }

    function oskEnter(): void {
        if (oskTarget === field)
            submit();
        else
            oskEntered();
    }

    implicitWidth: 380
    implicitHeight: cardBody.implicitHeight + padding * 2
    padding: 24
    radius: Theme.radius + 6

    onAuthChanged: {
        hint = "";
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

        // Enter logs in only from the password field (typing in it, or its row
        // selected in NORMAL; an empty field there starts typing instead).
        function onAction(name: string, count: int): void {
            if (name !== "activate" || !root.active)
                return;
            if (root.nav.mode === "insert" && field.activeFocus && root.inputEnabled)
                root.submit();
            else if (root.nav.mode === "normal" && root.fieldSelected) {
                if (field.text === "")
                    root.nav.mode = "insert";
                else
                    root.submit();
            }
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
                color: Qt.alpha(Theme.primary, 0.25)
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
            readonly property bool hot: root.fieldSelected || fieldHover.hovered

            width: parent.width
            height: 40
            radius: height / 2
            color: hot && !field.activeFocus ? Qt.alpha(Theme.primary, 0.2) : Qt.alpha(Theme.bg, 0.45)
            border.width: field.activeFocus || hot ? 2 : 1
            border.color: root.auth.isError && field.text === "" ? Theme.urgent : (field.activeFocus || hot ? Theme.primary : Qt.alpha(Theme.fg, 0.12))

            Behavior on color {
                ColorAnimation {
                    duration: Theme.dur(120)
                }
            }

            HoverHandler {
                id: fieldHover

                cursorShape: Qt.IBeamCursor
            }

            TapHandler {
                onTapped: root.fieldClicked()
            }

            // On-screen keyboard toggle (mouse/touch only).
            Text {
                id: oskButton

                visible: root.oskAvailable
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: "\u{F030C}" // keyboard
                color: root.oskOpen ? Theme.primary : oskMouse.containsMouse ? Theme.fg : Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize + 4

                MouseArea {
                    id: oskMouse

                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.oskOpen = !root.oskOpen;
                        if (root.oskOpen)
                            root.oskRequested();
                    }
                }
            }

            VimTextField {
                id: field

                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: oskButton.visible ? 20 + oskButton.width + 8 : 20
                verticalAlignment: TextInput.AlignVCenter
                nav: root.nav
                focus: root.active && root.nav.mode === "insert" && root.inputEnabled
                onTextChanged: root.hint = ""
                readOnly: root.busy
                echoMode: root.auth.echo ? TextInput.Normal : TextInput.Password
                passwordCharacter: "●"
                color: Theme.fg
                selectionColor: Theme.primary
                // A long password never spills out of the pill: the dots shrink
                // to fit, down to half size, then the field scrolls (autoScroll).
                clip: true
                font.family: Theme.fontFamily
                font.pixelSize: Math.max(1, Math.floor((Theme.fontSize + 1) * dotScale))
                // Room between the password dots.
                font.letterSpacing: root.auth.echo ? 0 : 5 * dotScale

                // Dot size factor (1 → 0.5) that fits the whole password in the field.
                readonly property real dotScale: {
                    if (root.auth.echo || text.length === 0)
                        return 1;
                    const full = text.length * (dotMetrics.advanceWidth("●") + 5);
                    return Math.max(0.5, Math.min(1, (width - 4) / full));
                }

                FontMetrics {
                    id: dotMetrics

                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize + 1
                }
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
                font.pixelSize: Theme.fontSize + 1
            }
        }

        Text {
            width: parent.width
            height: Math.max(implicitHeight, Theme.fontSize + 4)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.hint !== "" ? root.hint : root.auth.message
            color: root.hint !== "" ? Theme.warn : root.auth.isError ? Theme.urgent : Theme.muted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 1
        }

        // Click/touch-only submit; the keyboard path is Enter in the field.
        Rectangle {
            id: submitButton

            readonly property bool can: A.canSubmit(root.auth)

            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(140, submitText.implicitWidth + 48)
            height: 36
            radius: height / 2
            opacity: can ? 1 : 0.5
            color: Qt.alpha(Theme.primary, submitMouse.pressed ? 0.55 : submitMouse.containsMouse && can ? 0.4 : 0.22)
            border.width: 1
            border.color: Qt.alpha(Theme.primary, submitMouse.containsMouse && can ? 0.9 : 0.5)
            scale: submitMouse.containsMouse && can ? 1.04 : 1

            Behavior on color {
                ColorAnimation {
                    duration: Theme.dur(120)
                }
            }

            Behavior on scale {
                NumberAnimation {
                    duration: Theme.dur(120)
                    easing.type: Easing.OutCubic
                }
            }

            Text {
                id: submitText

                anchors.centerIn: parent
                text: root.auth.phase === "submitting" ? "Checking…" : root.submitLabel + "  \u{F0054}"
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: true
            }

            MouseArea {
                id: submitMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: submitButton.can ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.submit()
            }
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
