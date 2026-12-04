import QtQuick
import qs.services
import qs.theme

// Fullest AI quota window: robot glyph + "% used", coloured warn/urgent at the
// [ai] thresholds. Hidden until quota data arrives. No popup in v1: the details
// (all windows, reset times, token/cost stats) go in the dashboard AI tab (M7).
BarWidget {
    id: root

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
