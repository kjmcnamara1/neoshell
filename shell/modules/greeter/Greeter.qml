pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.components
import qs.config
import qs.services
import qs.theme
import "../../components/auth.js" as A
import "../../components/authnav.js" as AN
import "greeter.js" as G

// greetd greeter (spec §8.11): the lockscreen layout (AuthScreen + AuthCard)
// plus a user and a session picker. NORMAL: j/k rows user/session/password/
// power, h/l change the value. User row: i/Enter edit the name (cursor at the
// end), c types a new one; Enter (or leaving INSERT) keeps it and moves to the
// password. Session row: Enter opens the session list (j/k, Enter, Esc).
// Password row: Enter logs in. Power: Enter twice. Everything also works by
// mouse/touch (hover selects, clicks act, the field's keyboard glyph opens an
// on-screen keyboard). Users: /etc/passwd (uid >= [greeter] minUid, login shells);
// sessions: [greeter] sessionDirs/*.desktop. The last user + session live in
// ShellState (state dir = the greeter cache dir). No Process here (lint guard).
Scope {
    id: root

    readonly property var rows: ["user", "session", "password", "power"]
    readonly property var powerActions: Config.get("lock.powerActions", ["suspend", "reboot", "poweroff"])
    readonly property string syncDir: Quickshell.env("NEOSHELL_GREETER_DIR") || Config.get("greeter.syncDir", "/var/lib/neoshell-greeter")
    property var users: []
    property var sessionMap: ({})
    readonly property var sessions: G.sortSessions(Object.keys(sessionMap).sort().map(k => sessionMap[k]))
    property int userIndex: 0
    property int sessionIndex: 0
    property bool sessionTouched: false
    // A name typed by hand that is not in /etc/passwd's list ("" = use userIndex).
    property string typedUser: ""
    readonly property var user: typedUser !== "" ? (users.find(u => u.name === typedUser) ?? {
            name: typedUser,
            display: typedUser,
            home: ""
        }) : (users[userIndex] || null)
    readonly property bool editingUser: vimNav.mode === "insert" && AN.rowName(nav, rows) === "user"
    // How the next user edit starts: "end" (cursor at the end), "clear", "click".
    property string editStart: "end"
    property bool sessionMenu: false
    property int sessionMenuIndex: 0
    readonly property var session: sessions[sessionIndex] || null
    property var nav: AN.initial(rows, "password")
    readonly property string primaryName: Compositor.focusedOutput || (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "") // qmllint disable missing-property

    function commitUser(text: string): void {
        const t = text.trim();
        if (t === "" || (user && t === user.name))
            return;
        const i = users.findIndex(u => u.name === t);
        if (i >= 0) {
            typedUser = "";
            userIndex = i;
        } else {
            typedUser = t;
        }
    }

    function pointAt(row: string, power: var): void {
        if (vimNav.mode === "normal" && !sessionMenu)
            nav = AN.point(nav, rows, row, power);
    }

    function editUser(how: string): void {
        editStart = how;
        nav = AN.point(nav, rows, "user");
        vimNav.mode = "insert";
    }

    function editPassword(): void {
        nav = AN.point(nav, rows, "password");
        vimNav.mode = "insert";
    }

    function openSessions(): void {
        if (sessions.length === 0)
            return;
        nav = AN.point(nav, rows, "session");
        vimNav.mode = "normal";
        sessionMenuIndex = sessionIndex;
        sessionMenu = true;
    }

    function pickSession(i: int): void {
        if (i >= 0 && i < sessions.length) {
            sessionIndex = i;
            sessionTouched = true;
        }
        sessionMenu = false;
    }

    function cycleRow(row: string, delta: int): void {
        if (row === "user" && users.length > 1) {
            const cur = users.findIndex(u => user && u.name === user.name);
            typedUser = "";
            userIndex = G.cycle(users.length, cur < 0 ? userIndex : cur, delta);
        } else if (row === "session" && sessions.length > 1) {
            sessionIndex = G.cycle(sessions.length, sessionIndex, delta);
            sessionTouched = true;
        }
    }

    function runPower(action: string): void {
        const argv = AN.powerArgv(action);
        if (argv.length === 0)
            return;
        if (greetd.mock)
            console.info("neoshell greeter (mock): would run " + JSON.stringify(argv));
        else
            Quickshell.execDetached(argv);
    }

    function handleNormal(name: string): void {
        if (sessionMenu) {
            if (name === "down" || name === "up")
                sessionMenuIndex = Math.max(0, Math.min(sessions.length - 1, sessionMenuIndex + (name === "down" ? 1 : -1)));
            else if (name === "activate")
                pickSession(sessionMenuIndex);
            return;
        }
        if (name === "clear_name" && AN.rowName(nav, rows) === "user")
            return editUser("clear");
        let r = null;
        if (name === "down" || name === "up")
            r = AN.move(nav, rows, name === "down" ? 1 : -1);
        else if (name === "left" || name === "right")
            r = AN.change(nav, rows, name === "right" ? 1 : -1, powerActions);
        else if (name === "activate")
            r = AN.activate(nav, rows, powerActions);
        if (!r)
            return;
        nav = r.nav;
        if (!r.effect)
            return;
        if (r.effect.type === "insert")
            vimNav.mode = "insert";
        else if (r.effect.type === "edit")
            editUser("end");
        else if (r.effect.type === "menu")
            openSessions();
        else if (r.effect.type === "cycle")
            cycleRow(r.effect.row, r.effect.delta);
        else if (r.effect.type === "power")
            runPower(r.effect.action);
    }

    function submit(text: string): void {
        if (!session) {
            greetd.auth = A.error(greetd.auth, "No session found in " + Config.get("greeter.sessionDirs", []).join(", "));
            return;
        }
        greetd.command = G.splitExec(session.exec);
        greetd.environment = G.sessionEnv(session);
        greetd.submit(text);
    }

    onUserChanged: {
        if (user)
            Qt.callLater(greetd.start);
    }
    onSessionsChanged: {
        if (!sessionTouched)
            sessionIndex = G.indexOf(sessions, "name", ShellState.get("greeterSession", ""));
    }

    FileView {
        path: Quickshell.env("NEOSHELL_GREETER_PASSWD") || "/etc/passwd"
        onLoaded: {
            root.users = G.parsePasswd(text(), Config.get("greeter.minUid", 1000));
            root.userIndex = G.indexOf(root.users, "name", ShellState.get("greeterUser", ""));
        }
    }

    Instantiator {
        model: Config.get("greeter.sessionDirs", ["/usr/share/wayland-sessions"])

        delegate: Instantiator {
            id: dirScan

            required property string modelData

            model: FolderListModel {
                folder: "file://" + dirScan.modelData
                nameFilters: ["*.desktop"]
                showDirs: false
            }

            delegate: FileView {
                required property string filePath

                path: filePath
                onLoaded: {
                    const s = G.parseDesktop(text(), filePath);
                    const next = Object.assign({}, root.sessionMap);
                    if (s)
                        next[filePath] = s;
                    root.sessionMap = next;
                }
            }
        }
    }

    GreetdAuth {
        id: greetd

        user: root.user ? root.user.name : ""
        onLaunched: {
            ShellState.set("greeterUser", root.user ? root.user.name : null);
            ShellState.set("greeterSession", root.session ? root.session.name : null);
            ShellState.saveNow(); // the quit in GreetdAuth ends this process; the debounce would lose it
            if (mock) {
                auth = A.info(auth, "mock: would launch " + JSON.stringify(command));
                mockRestart.restart();
            }
        }
    }

    Timer {
        id: mockRestart

        interval: 3000
        onTriggered: greetd.start()
    }

    VimNav {
        id: vimNav

        hasInput: true
        mode: "insert"
        tables: {
            const k = Config.get("keys", ({}));
            return Object.assign({}, k, {
                normal: Object.assign({}, k.normal, k.auth)
            });
        }
        onAction: (name, count) => {
            if (mode === "normal")
                root.handleNormal(name);
            else if (name === "activate" && root.editingUser)
                root.nav = AN.point(root.nav, root.rows, "password"); // keeps the name (see onEditingUserChanged)
        }
        onCloseRequested: {
            if (root.sessionMenu)
                root.sessionMenu = false;
            else
                root.nav = AN.cancel(root.nav).nav;
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win

            required property ShellScreen modelData
            readonly property bool primary: modelData.name === root.primaryName

            screen: modelData
            color: "black"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "neoshell:greeter"
            WlrLayershell.keyboardFocus: primary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                id: keySink

                anchors.fill: parent
                focus: true
                Keys.onPressed: event => vimNav.handle(event)

                // NORMAL: keys go here; INSERT: the user name or the password field.
                function placeFocus(): void {
                    if (!greeterCard.active)
                        return;
                    if (vimNav.mode !== "insert") {
                        keySink.forceActiveFocus();
                        return;
                    }
                    if (!root.editingUser) {
                        greeterCard.input.forceActiveFocus();
                        return;
                    }
                    const f = userPicker.field;
                    if (root.editStart === "clear")
                        f.text = "";
                    if (root.editStart !== "click")
                        f.cursorPosition = f.text.length;
                    root.editStart = "end";
                    f.forceActiveFocus();
                }

                Connections {
                    target: vimNav

                    function onModeChanged(): void {
                        keySink.placeFocus();
                    }
                }

                Connections {
                    target: root

                    function onEditingUserChanged(): void {
                        if (!root.editingUser)
                            root.commitUser(userPicker.field.text);
                        greeterCard.oskTarget = root.editingUser ? userPicker.field : greeterCard.input;
                        keySink.placeFocus();
                    }

                    function onUserChanged(): void {
                        if (!root.editingUser)
                            userPicker.field.text = root.user ? root.user.name : "";
                    }
                }

                AuthScreen {
                    anchors.fill: parent
                    wallpaper: Wallpaper.pathFor(win.modelData.name)
                    card: win.primary ? greeterCard : null
                    layout: Compositor.keyboardLayout
                    battery: UPower.displayDevice && UPower.displayDevice.isLaptopBattery ? Math.round(UPower.displayDevice.percentage * 100) + "%" + (UPower.onBattery ? "" : " ⚡") : ""
                    powerActions: root.powerActions
                    powerIndex: root.nav.power
                    powerSelected: vimNav.mode === "normal" && AN.rowName(root.nav, root.rows) === "power"
                    confirm: root.nav.confirm
                    note: greetd.mock ? "MOCK" : ""
                    onPowerHovered: index => root.pointAt("power", index)
                    onPowerClicked: index => {
                        root.nav = AN.point(root.nav, root.rows, "power", index);
                        vimNav.mode = "normal";
                        root.handleNormal("activate");
                    }
                }

                AuthCard {
                    id: greeterCard

                    visible: win.primary
                    nav: vimNav
                    active: win.primary
                    auth: greetd.auth
                    userName: root.user ? root.user.name : ""
                    avatars: root.user ? ["/var/lib/AccountsService/icons/" + root.user.name, root.syncDir + "/faces/" + root.user.name, root.user.home + "/.face", root.user.home + "/.face.icon"] : []
                    layout: Compositor.keyboardLayout
                    fieldSelected: vimNav.mode === "normal" && AN.rowName(root.nav, root.rows) === "password"
                    inputEnabled: !root.editingUser
                    onFieldHoveredChanged: if (fieldHovered)
                        root.pointAt("password", undefined)
                    onFieldClicked: root.editPassword()
                    onOskRequested: {
                        if (!root.editingUser)
                            root.editPassword();
                    }
                    onOskEntered: root.nav = AN.point(root.nav, root.rows, "password")
                    rows: [
                        AuthPicker {
                            id: userPicker

                            label: "user"
                            editable: true
                            editing: root.editingUser
                            nav: vimNav
                            hint: root.user && root.user.display !== root.user.name ? root.user.display : ""
                            cycles: root.users.length > 1
                            selected: vimNav.mode === "normal" && AN.rowName(root.nav, root.rows) === "user"
                            Component.onCompleted: field.text = root.user ? root.user.name : ""
                            onHoveredChanged: if (hovered)
                                root.pointAt("user", undefined)
                            onCycled: delta => root.cycleRow("user", delta)
                            onActivated: {
                                if (!root.editingUser)
                                    root.editUser("click");
                            }
                        },
                        AuthPicker {
                            label: "session"
                            value: root.session ? root.session.name : "no sessions"
                            cycles: root.sessions.length > 1
                            selected: vimNav.mode === "normal" && AN.rowName(root.nav, root.rows) === "session"
                            onHoveredChanged: if (hovered)
                                root.pointAt("session", undefined)
                            onCycled: delta => root.cycleRow("session", delta)
                            onActivated: root.openSessions()
                        }
                    ]
                    onSubmitted: text => root.submit(text)
                }

                // Session list (Enter / click on the session row): j/k or hover,
                // Enter or click picks, Esc or a click outside closes.
                Item {
                    anchors.fill: parent
                    visible: win.primary && root.sessionMenu

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.sessionMenu = false
                    }

                    GlassPanel {
                        id: menuPanel

                        anchors.centerIn: parent
                        width: 360
                        height: menuCol.implicitHeight + 2 * padding
                        padding: 10
                        shadow: Theme.shadow

                        // No compositor blur on the greeter: keep the card behind legible.
                        Rectangle {
                            x: -menuPanel.padding
                            y: -menuPanel.padding
                            width: menuPanel.width
                            height: menuPanel.height
                            radius: Theme.radius
                            color: Qt.alpha(Theme.bg, 0.9)
                        }

                        Column {
                            id: menuCol

                            width: parent.width

                            Text {
                                leftPadding: 10
                                bottomPadding: 6
                                text: "SESSION"
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize - 2
                                font.bold: true
                            }

                            Repeater {
                                model: root.sessions

                                Rectangle {
                                    id: sessRow

                                    required property var modelData
                                    required property int index

                                    width: menuCol.width
                                    height: 36
                                    radius: 8
                                    color: Qt.alpha(Theme.primary, root.sessionMenuIndex === index ? 0.22 : 0)

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: Theme.dur(90)
                                        }
                                    }

                                    Text {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: sessRow.modelData.name
                                        color: sessRow.index === root.sessionIndex ? Theme.primary : Theme.fg
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                        font.bold: sessRow.index === root.sessionIndex
                                    }

                                    Text {
                                        anchors.right: parent.right
                                        anchors.rightMargin: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: sessRow.index === root.sessionIndex
                                        text: "\u{F012C}" // check
                                        color: Theme.primary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: root.sessionMenuIndex = sessRow.index
                                        onClicked: root.pickSession(sessRow.index)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
