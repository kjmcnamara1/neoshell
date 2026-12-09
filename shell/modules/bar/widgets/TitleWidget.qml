import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services

// App icon and title of the window active on this output's active workspace.
BarWidget {
    id: root

    readonly property string output: bar ? bar.screen.name : ""
    readonly property var window: {
        const ws = Compositor.workspaces.find(w => w.output === output && w.is_active);
        return ws ? Compositor.windows.find(w => w.id === ws.active_window_id) ?? null : null;
    }
    readonly property real dim: window && window.is_focused ? 1 : 0.7

    shown: window !== null
    spacing: 6

    IconImage {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        implicitSize: 16
        opacity: root.dim
        source: {
            const id = root.window ? root.window.app_id || "" : "";
            const e = DesktopEntries.heuristicLookup(id);
            return Quickshell.iconPath(e ? e.icon : id, true) || Quickshell.iconPath("application-x-executable", true);
        }
    }

    BarText {
        width: Math.min(implicitWidth, 420)
        text: root.window ? root.window.title : ""
        opacity: root.dim
    }
}
