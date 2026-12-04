pragma ComponentBehavior: Bound

import QtQuick
import qs.services

// Workspaces of the bar's output with their active window; Enter focuses one.
BarPopup {
    id: root

    readonly property var list: widget ? widget.list : []

    function activate(i: int): void {
        if (i >= 0 && i < list.length)
            Niri.focusWorkspace(widget.output, list[i].idx);
    }

    function windowTitle(id: var): string {
        const w = Niri.windows.find(x => x.id === id);
        return w ? (w.app_id || w.title) : "";
    }

    count: list.length

    Repeater {
        model: root.list

        PopupRow {
            required property var modelData
            required property int index

            glyph: String(modelData.idx)
            label: (modelData.name ? modelData.name + "  " : "") + root.windowTitle(modelData.active_window_id)
            detail: modelData.is_focused ? "focused" : modelData.is_active ? "active" : ""
            active: modelData.is_focused
            dim: !modelData.occupied
            selected: root.current === index
            onClicked: root.activate(index)
        }
    }
}
