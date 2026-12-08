pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// Screen temperature (Gamma). Day (off): muted sun, only on hover. Manual:
// moon. Auto: sun+moon. Hidden while wlsunset is missing. Wheel: ±100 K.
BarWidget {
    id: root

    shown: Gamma.available
    idle: Gamma.mode !== "auto" && Gamma.mode !== "manual"
    ownsWheel: true
    onScrolled: steps => Gamma.setTemp(Gamma.current + 100 * steps)

    popup: Component {
        NightlightPopup {}
    }

    BarText {
        glyph: true
        // weather-sunny / weather-night / theme-light-dark
        text: String.fromCodePoint(Gamma.mode === "manual" ? 0xF0594 : Gamma.mode === "auto" ? 0xF050E : 0xF0599)
        color: root.idle ? root.tint : Gamma.problem !== "" ? Theme.urgent : Theme.fg
    }
}
