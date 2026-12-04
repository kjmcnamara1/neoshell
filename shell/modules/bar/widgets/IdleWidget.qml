import QtQuick
import Quickshell.Wayland
import qs.services
import qs.theme

// Idle-inhibitor toggle; the choice persists in ShellState (`idleInhibit`).
BarWidget {
    id: root

    readonly property bool on: ShellState.get("idleInhibit", false)

    onTriggered: ShellState.set("idleInhibit", on ? null : true)

    IdleInhibitor {
        window: root.bar
        enabled: root.on
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(root.on ? 0xF0176 : 0xF06CA) // coffee / coffee_outline
        color: root.on ? Theme.accent : Theme.fg
    }
}
