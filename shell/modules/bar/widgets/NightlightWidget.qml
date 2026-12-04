pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// Screen temperature (Gamma service); hidden while wlsunset is missing. Wheel
// changes the manual temperature by 100 K.
BarWidget {
    id: root

    readonly property bool on: Gamma.mode === "auto" || Gamma.mode === "manual"

    shown: Gamma.available
    onScrolled: steps => Gamma.setTemp(Gamma.temp + 100 * steps)

    popup: Component {
        NightlightPopup {
            widget: root
        }
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(0xF0594) // weather_night
        color: root.on ? Theme.accent : Theme.muted
    }

    BarText {
        visible: text !== ""
        text: Gamma.mode === "manual" ? Gamma.temp + "K" : Gamma.mode === "auto" ? "auto" : ""
    }
}
