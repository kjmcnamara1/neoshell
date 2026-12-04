import QtQuick
import qs.services

// Title of the window active on this output's active workspace.
BarWidget {
    id: root

    readonly property string output: bar ? bar.screen.name : ""
    readonly property var window: {
        const ws = Niri.workspaces.find(w => w.output === output && w.is_active);
        return ws ? Niri.windows.find(w => w.id === ws.active_window_id) ?? null : null;
    }

    shown: window !== null

    BarText {
        width: Math.min(implicitWidth, 420)
        text: root.window ? root.window.title : ""
        opacity: root.window && root.window.is_focused ? 1 : 0.7
    }
}
