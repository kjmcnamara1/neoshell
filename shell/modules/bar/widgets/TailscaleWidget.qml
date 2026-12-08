pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// Tailscale mark (TailscaleMark) in primary while connected, muted while off; hidden when not
// installed. Click: tailnet, online devices, copy actions, on/off.
BarWidget {
    id: root

    readonly property color tone: Tailscale.running ? Theme.primary : Theme.muted
    readonly property real dot: Math.max(3, Math.round(Theme.fontSize * 0.32))

    shown: Tailscale.available

    popup: Component {
        TailscalePopup {}
    }

    TailscaleMark {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        dot: root.dot
        tone: root.tone
    }
}
