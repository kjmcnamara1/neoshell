pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.services
import "barnav.js" as BarNav

// Top bar on every screen. Sole owner of bar focus mode (barnav.js): which
// output's bar has it and the {idle | bar | popup} state.
// nsh bar toggle | show | hide | focus
Scope {
    id: root

    readonly property int barHeight: Config.get("bar.height", 30)
    readonly property var left: Config.get("bar.left", [])
    readonly property var center: Config.get("bar.center", [])
    readonly property var right: Config.get("bar.right", [])
    readonly property bool hidden: ShellState.get("barHidden", false)

    property string navOutput: ""
    property var nav: BarNav.idle()
    // Entered by `nsh bar focus` (takes the keyboard), not by a mouse click.
    property bool keyboard: false

    function windowFor(output: string): var {
        const all = variants.instances;
        for (let i = 0; i < all.length; i++)
            if (all[i].modelData.name === output)
                return all[i];
        return all.length > 0 ? all[0] : null;
    }

    function step(action: string): void {
        const w = windowFor(navOutput);
        if (!w) {
            release();
            return;
        }
        const r = BarNav.step(nav, action, w.navCtx());
        nav = r.state;
        if (nav.mode === "idle")
            keyboard = false;
        if (r.effect)
            w.apply(r.effect);
    }

    // Mouse: open/close a widget's popup (enters focus mode on that bar).
    function togglePopup(w: var, index: int): void {
        if (index < 0)
            return;
        const from = navOutput === w.modelData.name ? nav : BarNav.idle();
        if (from !== nav)
            keyboard = false;
        navOutput = w.modelData.name;
        nav = BarNav.toggle(from, index, w.navCtx());
        if (nav.mode === "idle")
            keyboard = false;
    }

    function focus(): void {
        const w = hidden ? null : windowFor(Niri.focusedOutput);
        if (!w)
            return;
        navOutput = w.modelData.name;
        nav = BarNav.focus(w.navCtx());
        keyboard = nav.mode !== "idle";
    }

    function release(): void {
        nav = BarNav.idle();
        keyboard = false;
    }

    function setHidden(h: bool): void {
        release();
        ShellState.set("barHidden", h ? true : null);
    }

    // The dashboard takes the keyboard: leave bar focus mode (and any popup).
    Connections {
        function onDashboardRequested(tab: string): void {
            root.release();
        }

        target: ShellState
    }

    IpcHandler {
        target: "bar"

        function toggle(): void {
            root.setHidden(!root.hidden);
        }
        function show(): void {
            root.setHidden(false);
        }
        function hide(): void {
            root.setHidden(true);
        }
        function focus(): void {
            root.focus();
        }
    }

    Variants {
        id: variants

        model: Quickshell.screens

        BarWindow {
            owner: root
        }
    }
}
