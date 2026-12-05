import QtQuick
import qs.services
import qs.theme

// Tailscale state (hidden when not installed); click: tailnet, online devices,
// copy actions, on/off.
BarWidget {
    shown: Tailscale.available

    popup: Component {
        TailscalePopup {}
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(0xF0484) // vpn
        color: Tailscale.running ? Theme.accent : Theme.muted
    }
}
