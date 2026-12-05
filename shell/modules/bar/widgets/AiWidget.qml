import QtQuick
import qs.services
import qs.theme

// Fullest AI quota window: robot glyph + "% used", coloured warn/urgent at the
// [ai] thresholds. Hidden until quota data arrives. Click: quotas and usage.
BarWidget {
    id: root

    readonly property var quota: Ai.topQuota
    readonly property color level: !quota ? Theme.fg : quota.level === "urgent" ? Theme.urgent : quota.level === "warn" ? Theme.warn : Theme.fg

    shown: Ai.ready

    popup: Component {
        AiPopup {}
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(0xF06A9) // robot
        color: root.level
    }

    BarText {
        text: root.quota ? Math.round(root.quota.percent) + "%" : ""
        color: root.level
    }
}
