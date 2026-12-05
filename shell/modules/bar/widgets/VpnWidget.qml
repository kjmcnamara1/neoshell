import QtQuick
import qs.services
import qs.theme

// Proton VPN: shield (filled + accent when connected); click: connect, pins,
// countries. Hidden while neither the CLI nor a Proton connection exists.
BarWidget {
    shown: Vpn.cli || Vpn.connected

    popup: Component {
        VpnPopup {}
    }

    BarText {
        glyph: true
        // shield-lock / shield-off-outline
        text: String.fromCodePoint(Vpn.connected ? 0xF099D : 0xF099E)
        color: Vpn.busy ? Theme.warn : Vpn.connected ? Theme.primary : Theme.muted
    }
}
