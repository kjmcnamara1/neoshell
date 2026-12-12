pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.components
import qs.config
import qs.services
import "../../components/authnav.js" as AN

// Session lock (spec §8.10): one WlSessionLockSurface per screen, the AuthCard
// on the screen that was focused when locking, a clock elsewhere. PAM config
// `[lock] pamConfig` in `[lock] pamDir`; NEOSHELL_AUTH_MOCK=1 accepts `test`
// and only logs power actions (nested dev). `locked` is mirrored to ShellState
// so a restarted shell locks again (`[lock] relockOnStart`).
// No Process here (spec §3.1 lint rule): logind lives in services/Logind.
Scope {
    id: root

    readonly property bool mock: Quickshell.env("NEOSHELL_AUTH_MOCK") === "1"
    readonly property string pamDir: Quickshell.env("NEOSHELL_PAM_DIR") || Config.get("lock.pamDir", "/etc/pam.d")
    readonly property string pamConfigured: Config.get("lock.pamConfig", "neoshell")
    // greeter/pam-neoshell is `auth include login`, so `login` is the same
    // check; use it until greeter/install.sh puts the neoshell file in place.
    property string pamConfig: pamConfigured
    readonly property var powerActions: Config.get("lock.powerActions", ["suspend", "reboot", "poweroff"])
    readonly property var rows: ["password", "power"]
    property bool locked: false
    property string cardOutput: ""
    property var nav: AN.initial(rows, "password")

    function lock(): string {
        if (locked)
            return "ok: already locked";
        if (!mock && !pamReady()) {
            const msg = "error: neither " + pamDir + "/" + pamConfigured + " nor " + pamDir + "/" + pamFallback + " exists; not locking";
            Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "neoshell", "Lock refused", msg]);
            return msg;
        }
        const s = Compositor.focusedScreen();
        cardOutput = s ? s.name : "";
        nav = AN.initial(rows, "password");
        vimNav.mode = "insert";
        pam.start();
        locked = true;
        ShellState.set("locked", true);
        return "ok";
    }

    function unlock(): void {
        locked = false;
        Logind.lockReady = false;
        pam.cancel();
        ShellState.set("locked", null);
    }

    function runPower(action: string): void {
        const argv = AN.powerArgv(action);
        if (argv.length === 0)
            return;
        if (mock) {
            console.info("neoshell lock (mock): would run " + JSON.stringify(argv));
            return;
        }
        Quickshell.execDetached(argv);
    }

    // Mouse hover moves the NORMAL-mode selection like j/k.
    function pointAt(row: string, power: var): void {
        if (vimNav.mode === "normal")
            nav = AN.point(nav, rows, row, power);
    }

    function editPassword(): void {
        nav = AN.point(nav, rows, "password");
        vimNav.mode = "insert";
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
        if (r.effect && r.effect.type === "insert")
            vimNav.mode = "insert";
        else if (r.effect && r.effect.type === "power")
            runPower(r.effect.action);
    }

    readonly property string pamFallback: Config.get("lock.pamFallback", "login")

    // PAM refuses to start without its config; never lock into a dead end.
    function pamReady(): bool {
        for (const name of [pamConfigured, pamFallback]) {
            pamFile.path = name ? pamDir + "/" + name : "";
            if (pamFile.check()) {
                pamConfig = name;
                return true;
            }
        }
        return false;
    }

    FileView {
        id: pamFile

        // Re-read now (blocking), so a file installed after startup counts.
        function check(): bool {
            reload();
            return text() !== "";
        }

        blockAllReads: true
        printErrors: false
    }

    PamAuth {
        id: pam

        mock: root.mock
        config: root.pamConfig
        configDirectory: root.pamDir
        onSucceeded: root.unlock()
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

    Component.onCompleted: {
        Logind.enabled = true;
        if (Config.get("lock.relockOnStart", true) && ShellState.get("locked", false) === true) {
            console.warn("neoshell: shell restarted while locked; locking again");
            lock();
        }
    }
    Component.onDestruction: Logind.enabled = false

    Connections {
        target: Idle

        function onLockRequested(): void {
            root.lock();
        }
    }

    Connections {
        target: Logind

        function onSleepRequested(): void {
            root.lock();
        }
        function onLockRequested(): void {
            root.lock();
        }
        function onUnlockRequested(): void {
            // loginctl unlock-session: only honoured in mock (dev) mode, a
            // real unlock needs the password.
            if (root.mock && root.locked)
                root.unlock();
        }
    }

    WlSessionLock {
        id: sessionLock

        locked: root.locked
        onSecureChanged: Logind.lockReady = secure && root.locked

        WlSessionLockSurface {
            id: surface

            readonly property bool primary: screen && (screen.name === root.cardOutput || (root.cardOutput === "" || !Quickshell.screens.some(s => s.name === root.cardOutput)) && Quickshell.screens[0] === screen) // qmllint disable missing-property

            color: "black"

            Item {
                id: keySink

                // niri gives the keyboard to the lock surface under the cursor, not the
                // focused output (niri.rs lock_surface_focus), so the card follows it.
                readonly property bool keyboardFocused: Window.active
                onKeyboardFocusedChanged: if (keyboardFocused && surface.screen) // qmllint disable missing-property
                    root.cardOutput = surface.screen.name // qmllint disable missing-property

                anchors.fill: parent
                focus: true
                Keys.onPressed: event => vimNav.handle(event)

                // NORMAL: keys go here; INSERT: the card's field takes them.
                Connections {
                    target: vimNav

                    function onModeChanged(): void {
                        if (vimNav.mode === "insert" && authCard.active)
                            authCard.input.forceActiveFocus();
                        else
                            keySink.forceActiveFocus();
                    }
                }

                Connections {
                    target: Logind

                    function onWoke(): void {
                        authScreen.syncClock();
                    }
                }

                AuthScreen {
                    id: authScreen

                    anchors.fill: parent
                    wallpaper: surface.screen ? Wallpaper.pathFor(surface.screen.name) : "" // qmllint disable missing-property
                    card: surface.primary ? authCard : null
                    layout: Compositor.keyboardLayout
                    battery: UPower.displayDevice && UPower.displayDevice.isLaptopBattery ? Math.round(UPower.displayDevice.percentage * 100) + "%" + (UPower.onBattery ? "" : " ⚡") : ""
                    powerActions: root.powerActions
                    powerIndex: root.nav.power
                    powerSelected: vimNav.mode === "normal" && AN.rowName(root.nav, root.rows) === "power"
                    confirm: root.nav.confirm
                    note: root.mock ? "MOCK" : ""
                    onPowerHovered: index => root.pointAt("power", index)
                    onPowerClicked: index => {
                        root.nav = AN.point(root.nav, root.rows, "power", index);
                        vimNav.mode = "normal";
                        root.handleNormal("activate");
                    }
                }

                AuthCard {
                    id: authCard

                    visible: surface.primary
                    nav: vimNav
                    active: surface.primary
                    auth: pam.auth
                    userName: Quickshell.env("USER") || ""
                    avatars: [Paths.home + "/.face", Paths.home + "/.face.icon"]
                    layout: Compositor.keyboardLayout
                    fieldSelected: vimNav.mode === "normal" && AN.rowName(root.nav, root.rows) === "password"
                    submitLabel: "Unlock"
                    onSubmitted: text => pam.submit(text)
                    onFieldHoveredChanged: if (fieldHovered)
                        root.pointAt("password", undefined)
                    onFieldClicked: root.editPassword()
                    onOskRequested: root.editPassword()
                }
            }
        }
    }

    IpcHandler {
        target: "lock"

        function lock(): string {
            return root.lock();
        }
        function isLocked(): bool {
            return root.locked;
        }
    }
}
