pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.services

// Top bar on every screen. Owns which popup is open (one at a time, any output).
// The bar itself never takes the keyboard; an open popup does.
// nsh bar toggle | show | hide | popup <widget id> | close
Scope {
    id: root

    readonly property int barHeight: Config.get("bar.height", 40)
    readonly property var left: Config.get("bar.left", [])
    readonly property var centerLeft: Config.get("bar.centerLeft", [])
    readonly property var center: Config.get("bar.center", [])
    readonly property var centerRight: Config.get("bar.centerRight", [])
    readonly property var right: Config.get("bar.right", [])
    readonly property bool hidden: ShellState.get("barHidden", false)

    // The BarWidget whose popup is open (null = none).
    property var openWidget: null

    function windowFor(output: string): var {
        const all = variants.instances;
        for (let i = 0; i < all.length; i++)
            if (all[i].modelData.name === output)
                return all[i];
        return all.length > 0 ? all[0] : null;
    }

    function togglePopup(w: var): void {
        openWidget = openWidget === w || !w || !w.popup ? null : w;
    }

    function close(): void {
        openWidget = null;
    }

    // `nsh bar popup <id>`: toggle that widget's popup on the focused output.
    function popup(id: string): string {
        const win = hidden ? null : windowFor(Compositor.focusedOutput);
        const w = win ? win.widgetById(id) : null;
        if (!w)
            return "no bar widget '" + id + "' on " + Compositor.focusedOutput;
        if (w.popup)
            togglePopup(w);
        else
            w.triggered();
        return "ok";
    }

    function setHidden(h: bool): void {
        close();
        ShellState.set("barHidden", h ? true : null);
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
        function popup(id: string): string {
            return root.popup(id);
        }
        function close(): void {
            root.close();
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
