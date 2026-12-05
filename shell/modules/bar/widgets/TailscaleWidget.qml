pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// Tailscale mark (3×3 dots: the middle row and bottom centre solid, the rest
// faint) in primary while connected, muted while off; hidden when not
// installed. Click: tailnet, online devices, copy actions, on/off.
BarWidget {
    id: root

    readonly property color tone: Tailscale.running ? Theme.primary : Theme.muted
    readonly property real dot: Math.max(3, Math.round(Theme.fontSize * 0.32))

    shown: Tailscale.available

    popup: Component {
        TailscalePopup {}
    }

    Grid {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        columns: 3
        spacing: Math.round(root.dot * 0.55)

        Repeater {
            model: [0.35, 0.35, 0.35, 1, 1, 1, 0.35, 1, 0.35]

            Rectangle {
                required property real modelData

                width: root.dot
                height: root.dot
                radius: root.dot / 2
                color: root.tone
                opacity: Tailscale.running ? modelData : modelData * 0.8
            }
        }
    }
}
