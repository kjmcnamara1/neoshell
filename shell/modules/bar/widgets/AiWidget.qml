import QtQuick
import qs.services
import qs.theme

// AI quota: robot glyph only, coloured warn/urgent at the [ai] thresholds by the
// default agent's fullest window or the fullest overall ([ai] barQuota). Hidden
// until quota data arrives. Click: quotas and usage.
BarWidget {
    id: root

    readonly property var quota: Ai.barQuota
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
}
