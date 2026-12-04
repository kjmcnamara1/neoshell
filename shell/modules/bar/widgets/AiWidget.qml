import QtQuick
import qs.services
import qs.theme

// Fullest AI quota window: robot glyph + "% used", coloured warn/urgent at the
// [ai] thresholds. Hidden until quota data arrives. Click/Enter opens
// the dashboard AI tab (all windows, reset times, token/cost stats).
BarWidget {
    id: root

    onTriggered: ShellState.dashboardRequested("ai")

    readonly property var quota: Ai.topQuota
    readonly property color tint: !quota ? Theme.fg : quota.level === "urgent" ? Theme.urgent : quota.level === "warn" ? Theme.warn : Theme.fg

    shown: Ai.ready

    BarText {
        glyph: true
        text: String.fromCodePoint(0xF06A9) // robot
        color: root.tint
    }

    BarText {
        text: root.quota ? Math.round(root.quota.percent) + "%" : ""
        color: root.tint
    }
}
