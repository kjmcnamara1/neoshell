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
import "../../components/auth.js" as A
import "../../components/authnav.js" as AN
import "greeter.js" as G

// greetd greeter (spec §8.11): the lockscreen layout (AuthScreen + AuthCard)
// plus a user and a session picker. NORMAL: j/k rows user/session/password/
// power, h/l change the value, i/Enter the password field; Enter twice runs a
// power action. Users: /etc/passwd (uid >= [greeter] minUid, login shells);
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
    readonly property var user: users[userIndex] || null
    readonly property var session: sessions[sessionIndex] || null
    property var nav: AN.initial(rows, "password")
    readonly property string primaryName: Niri.focusedOutput || (Quickshell.screens.length > 0 ? Quickshell.screens[0].name : "") // qmllint disable missing-property

    function cycleRow(row: string, delta: int): void {
        if (row === "user" && users.length > 1) {
            userIndex = G.cycle(users.length, userIndex, delta);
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
        onAction: (name, count) => {
            if (mode === "normal")
                root.handleNormal(name);
        }
        onCloseRequested: root.nav = AN.cancel(root.nav).nav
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

                // NORMAL: keys go here; INSERT: the card's field takes them.
                Connections {
                    target: vimNav

                    function onModeChanged(): void {
                        if (vimNav.mode === "insert" && greeterCard.active)
                            greeterCard.input.forceActiveFocus();
                        else
                            keySink.forceActiveFocus();
                    }
                }

                AuthScreen {
                    anchors.fill: parent
                    wallpaper: Wallpaper.pathFor(win.modelData.name)
                    card: win.primary ? greeterCard : null
                    layout: Niri.keyboardLayout
                    battery: UPower.displayDevice && UPower.displayDevice.isLaptopBattery ? Math.round(UPower.displayDevice.percentage * 100) + "%" + (UPower.onBattery ? "" : " ⚡") : ""
                    powerActions: root.powerActions
                    powerIndex: root.nav.power
                    powerSelected: vimNav.mode === "normal" && AN.rowName(root.nav, root.rows) === "power"
                    confirm: root.nav.confirm
                    note: greetd.mock ? "MOCK" : ""
                }

                AuthCard {
                    id: greeterCard

                    visible: win.primary
                    nav: vimNav
                    active: win.primary
                    auth: greetd.auth
                    userName: root.user ? root.user.name : ""
                    avatars: root.user ? ["/var/lib/AccountsService/icons/" + root.user.name, root.syncDir + "/faces/" + root.user.name, root.user.home + "/.face", root.user.home + "/.face.icon"] : []
                    layout: Niri.keyboardLayout
                    fieldSelected: vimNav.mode === "normal" && AN.rowName(root.nav, root.rows) === "password"
                    rows: [
                        AuthPicker {
                            label: "user"
                            value: root.user ? root.user.display : "no users"
                            cycles: root.users.length > 1
                            selected: vimNav.mode === "normal" && AN.rowName(root.nav, root.rows) === "user"
                            onCycled: delta => root.cycleRow("user", delta)
                        },
                        AuthPicker {
                            label: "session"
                            value: root.session ? root.session.name : "no sessions"
                            cycles: root.sessions.length > 1
                            selected: vimNav.mode === "normal" && AN.rowName(root.nav, root.rows) === "session"
                            onCycled: delta => root.cycleRow("session", delta)
                        }
                    ]
                    onSubmitted: text => root.submit(text)
                }
            }
        }
    }
}
