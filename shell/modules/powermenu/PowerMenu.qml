pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.services
import qs.components
import "powermenu.js" as P

// Power menu (neoshell:powermenu): a horizontal glass row of session actions.
// nsh powermenu toggle|open|close. h/l (j/k) move, Enter runs, one letter per
// action ([keys.powermenu]). Actions in [powermenu] hold run only after their
// key (or Enter, or the mouse button) is held for holdMs while a bar fills;
// letting go early cancels. NEOSHELL_AUTH_MOCK=1 logs instead of running.
Scope {
    id: root

    property bool open: false
    readonly property bool mock: Quickshell.env("NEOSHELL_AUTH_MOCK") === "1"
    readonly property var list: P.actions(Config.get("powermenu.actions", ["lock", "suspend", "logout", "reboot", "poweroff"]))
    readonly property var holdIds: Config.get("powermenu.hold", ["logout", "hibernate", "reboot", "poweroff"])
    readonly property int holdMs: Math.max(100, Config.get("powermenu.holdMs", 1000))
    property var nav: P.initial(list, "")
    // Fills 0 -> 1 while nav.holding; the action runs when it reaches 1.
    property real holdProgress: 0
    // Key that started the current hold: its release cancels it.
    property int holdKey: 0

    onNavChanged: {
        if (nav.holding !== "") {
            if (holdAnim.holding !== nav.holding) {
                holdAnim.stop();
                holdProgress = 0;
                holdAnim.holding = nav.holding;
                holdAnim.start();
            }
        } else {
            holdAnim.holding = "";
            holdAnim.stop();
            holdProgress = 0;
            holdKey = 0;
        }
    }
    onOpenChanged: if (!open)
        nav = P.release(nav)

    // Not Theme.dur: with animations off the hold must still take holdMs.
    NumberAnimation {
        id: holdAnim

        property string holding: ""

        target: root
        property: "holdProgress"
        from: 0
        to: 1
        duration: root.holdMs
        onFinished: if (root.holdProgress >= 1)
            root.apply(P.complete(root.nav, root.list))
    }

    // Only navigation from [keys.normal]: its other letters (x, X, P, …) would
    // collide with the accelerators.
    readonly property var keyTable: {
        const normal = Config.get("keys.normal", {});
        const t = {};
        for (const a of ["left", "right", "down", "up", "first", "last", "activate", "close", "help"])
            if (normal[a])
                t[a] = normal[a];
        return Object.assign(t, Config.get("keys.powermenu", {}));
    }

    function show(): void {
        holdKey = 0;
        nav = P.initial(list, Config.get("powermenu.default", "lock"));
        open = true;
    }

    function apply(r): void {
        nav = r.state;
        if (!r.run)
            return;
        open = false;
        if (mock)
            console.log("neoshell powermenu (mock):", r.run.argv.join(" "));
        else
            Quickshell.execDetached(r.run.argv);
    }

    Connections {
        target: ShellState

        function onPowerMenuRequested(): void {
            root.show();
        }
    }

    IpcHandler {
        target: "powermenu"

        function toggle(): void {
            if (root.open)
                root.open = false;
            else
                root.show();
        }

        function open(): void {
            root.show();
        }

        function close(): void {
            root.open = false;
        }
    }

    GlassLoader {
        open: root.open

        GlassWindow {
            id: popup

            module: "powermenu"
            glass: panel
            shadow: Theme.shadow
            screen: Compositor.focusedScreen()
            implicitWidth: panel.implicitWidth + 2 * inset
            implicitHeight: panel.implicitHeight + 2 * inset
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            VimNavCore {
                id: vimNav

                tables: ({
                        normal: root.keyTable
                    })
                Component.onCompleted: reset()
                onCloseRequested: root.open = false
                onAction: (name, count) => {
                    const n = root.list.length;
                    if (name === "left" || name === "up")
                        root.nav = P.move(root.nav, root.list, -count);
                    else if (name === "right" || name === "down")
                        root.nav = P.move(root.nav, root.list, count);
                    else if (name === "first")
                        root.nav = P.jump(root.nav, root.list, 0);
                    else if (name === "last")
                        root.nav = P.jump(root.nav, root.list, n - 1);
                    else if (name === "activate")
                        root.apply(P.press(root.nav, root.list, root.nav.index, root.holdIds));
                    else if (name === "help")
                        hints.expanded = !hints.expanded;
                    else
                        root.apply(P.pressId(root.nav, root.list, name, root.holdIds));
                }
            }

            GlassPanel {
                id: panel

                readonly property real pad: Theme.s(18)

                x: popup.inset
                y: popup.inset
                implicitWidth: Math.max(row.implicitWidth, Theme.s(320)) + 2 * pad
                implicitHeight: column.implicitHeight + 2 * pad
                width: implicitWidth
                height: implicitHeight
                padding: pad

                Item {
                    focus: true
                    Keys.onPressed: event => {
                        // Key repeat while holding must not re-press or move.
                        if (event.isAutoRepeat) {
                            event.accepted = true;
                            return;
                        }
                        const key = event.key;
                        const before = root.nav.holding;
                        vimNav.handle(event);
                        if (root.nav.holding !== "" && root.nav.holding !== before)
                            root.holdKey = key;
                    }
                    Keys.onReleased: event => {
                        if (!event.isAutoRepeat && root.holdKey !== 0 && event.key === root.holdKey)
                            root.nav = P.release(root.nav);
                    }
                }

                Column {
                    id: column

                    anchors.fill: parent
                    spacing: Theme.s(14)

                    Row {
                        id: row

                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.s(10)

                        Repeater {
                            model: root.list

                            Rectangle {
                                id: tile

                                required property var modelData
                                required property int index
                                readonly property bool current: index === root.nav.index
                                readonly property bool confirming: current && root.nav.holding === modelData.id

                                width: Theme.s(104)
                                height: Theme.s(104)
                                radius: Theme.radius - 4
                                color: confirming ? Qt.alpha(Theme.urgent, 0.25) : current ? Qt.alpha(Theme.primary, 0.25) : Qt.alpha(Theme.surface, 0.5)
                                border.width: current ? 2 : 1
                                border.color: confirming ? Theme.urgent : current ? Theme.primary : Qt.alpha(Theme.border, 0.6)

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Theme.dur(120)
                                    }
                                }

                                Column {
                                    anchors.centerIn: parent
                                    spacing: Theme.s(6)

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: tile.modelData.glyph
                                        color: tile.confirming ? Theme.urgent : tile.current ? Theme.primary : Theme.fg
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize * 2.6
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: tile.modelData.title
                                        color: Theme.fg
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: vimNav.hint(tile.modelData.id)
                                        visible: text !== ""
                                        color: Theme.muted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSize - 2
                                        font.bold: true
                                    }
                                }

                                // Hold progress, filling left to right along the bottom.
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.bottom: parent.bottom
                                    anchors.margins: Theme.s(5)
                                    height: Theme.s(3)
                                    radius: height / 2
                                    width: (parent.width - 2 * Theme.s(5)) * (tile.confirming ? root.holdProgress : 0)
                                    color: Theme.urgent
                                    visible: tile.confirming
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    // Not onEntered: a tile that opens under the pointer would steal the default.
                                    onPositionChanged: root.nav = P.jump(root.nav, root.list, tile.index)
                                    onPressed: {
                                        root.holdKey = 0;
                                        root.apply(P.press(root.nav, root.list, tile.index, root.holdIds));
                                    }
                                    onReleased: root.nav = P.release(root.nav)
                                    onCanceled: root.nav = P.release(root.nav)
                                }
                            }
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        readonly property var sel: root.list[root.nav.index]
                        readonly property bool needsHold: sel ? root.holdIds.indexOf(sel.id) >= 0 : false
                        text: !sel ? "no actions ([powermenu] actions)" : root.nav.holding !== "" ? sel.title + " in " + (Math.max(0, (1 - root.holdProgress) * root.holdMs) / 1000).toFixed(1) + "s, let go to cancel" : needsHold ? "Hold " + (vimNav.hint(sel.id) || "Enter") + " to " + sel.title.toLowerCase() : sel.argv.join(" ")
                        color: root.nav.holding !== "" ? Theme.urgent : Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 1
                    }

                    KeyHints {
                        id: hints

                        width: parent.width
                        nav: vimNav
                        items: [
                            {
                                action: "left",
                                label: "prev"
                            },
                            {
                                action: "right",
                                label: "next"
                            },
                            {
                                action: "activate",
                                label: "run"
                            },
                            {
                                action: "close",
                                label: "close"
                            },
                            {
                                action: "help",
                                label: "keys"
                            }
                        ]
                    }
                }
            }
        }
    }
}
