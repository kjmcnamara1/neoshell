pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// Tailscale logo: 3×3 dots. Connected: the middle row and the bottom centre
// are solid, the other four faint; off: all nine faint, like Tailscale's own
// tray icon. `dot` is the dot diameter.
Grid {
    id: root

    property real dot: Math.max(3, Math.round(Theme.fontSize * 0.32))
    property color tone: Tailscale.running ? Theme.primary : Theme.muted

    columns: 3
    spacing: Math.round(dot * 0.55)

    Repeater {
        model: [0, 0, 0, 1, 1, 1, 0, 1, 0]

        Rectangle {
            required property int modelData

            width: root.dot
            height: root.dot
            radius: root.dot / 2
            color: root.tone
            opacity: Tailscale.running && modelData === 1 ? 1 : 0.3
        }
    }
}
