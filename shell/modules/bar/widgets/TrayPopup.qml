pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.theme

// Two pages: the tray items (Enter opens a menu or activates), then the chosen
// item's DBus menu (Enter triggers, l/Enter enters a submenu, h goes back).
BarPopup {
    id: root

    readonly property var trayItem: widget ? widget.menuItem : null
    property var stack: [] // open submenus (QsMenuEntry), innermost last
    readonly property bool menuPage: trayItem !== null
    readonly property var items: SystemTray.items.values // qmllint disable missing-property
    readonly property var entries: opener.children.values.filter(e => !e.isSeparator)

    function back(): void {
        if (stack.length > 0)
            stack = stack.slice(0, -1);
        else
            widget.menuItem = null;
    }

    function activate(i: int): void {
        if (!menuPage) {
            const it = items[i];
            if (!it)
                return;
            if (it.hasMenu) {
                widget.menuItem = it;
            } else {
                it.activate();
                widget.bar.owner.close();
            }
            return;
        }
        const e = entries[i];
        if (!e || !e.enabled)
            return;
        if (e.hasChildren) {
            stack = stack.concat([e]);
        } else {
            e.triggered();
            widget.bar.owner.close();
        }
    }

    function adjust(i: int, delta: int): void {
        if (!menuPage)
            return;
        if (delta < 0)
            back();
        else if (entries[i] && entries[i].hasChildren)
            activate(i);
    }

    count: menuPage ? entries.length : items.length
    onTrayItemChanged: stack = []
    Component.onDestruction: {
        if (widget)
            widget.menuItem = null;
    }
    hints: menuPage ? [
        {
            action: "down",
            label: "move"
        },
        {
            action: "activate",
            label: "select"
        },
        {
            action: "left",
            label: "back"
        },
        {
            action: "close",
            label: "close"
        }
    ] : [
        {
            action: "down",
            label: "move"
        },
        {
            action: "activate",
            label: "open"
        },
        {
            action: "close",
            label: "back"
        }
    ]

    QsMenuOpener {
        id: opener

        menu: root.stack.length > 0 ? root.stack[root.stack.length - 1] : root.trayItem ? root.trayItem.menu : null
    }

    Text {
        visible: root.menuPage
        width: parent.width
        text: root.trayItem ? (root.trayItem.tooltipTitle || root.trayItem.title || root.trayItem.id) + root.stack.map(e => " › " + e.text).join("") : ""
        elide: Text.ElideRight
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize - 1
        bottomPadding: 4
    }

    Repeater {
        model: root.menuPage ? [] : root.items

        PopupRow {
            required property SystemTrayItem modelData
            required property int index

            glyph: ""
            label: modelData.tooltipTitle || modelData.title || modelData.id
            detail: modelData.hasMenu ? "menu ›" : ""
            selected: root.current === index
            onClicked: root.activate(index)

            Image {
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                sourceSize: Qt.size(16, 16)
                source: parent.modelData.icon
            }
        }
    }

    Repeater {
        model: root.menuPage ? root.entries : []

        PopupRow {
            required property QsMenuEntry modelData
            required property int index

            // Entries are destroyed with their menu before the Repeater drops them.
            glyph: modelData?.checkState === Qt.Checked ? String.fromCodePoint(0xF012C) : ""
            label: String(modelData?.text ?? "").replace(/_(?!_)/g, "")
            detail: modelData?.hasChildren ? "›" : ""
            dim: !modelData?.enabled
            selected: root.current === index
            onClicked: root.activate(index)
        }
    }
}
