import QtQuick
import Quickshell.Wayland
import qs.services
import qs.theme

// Idle state. Hidden while idle may lock (muted on hover); white outline cup
// while media or an [idle] inhibitApps window holds it off; filled accent cup
// while inhibited by hand (click, `nsh idle inhibit`; persists in ShellState).
BarWidget {
    id: root

    readonly property bool manual: Idle.manual
    readonly property bool auto: !manual && Idle.inhibitReason !== ""

    idle: !manual && !auto
    onTriggered: ShellState.set("idleInhibit", manual ? null : true)

    // Also tells other idle daemons (hypridle, DMS) to hold off.
    IdleInhibitor {
        window: root.bar
        enabled: root.manual
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(root.manual ? 0xF0176 : 0xF06CA) // coffee / coffee-outline
        color: root.manual ? Theme.primary : root.auto ? Theme.fg : root.tint
    }
}
