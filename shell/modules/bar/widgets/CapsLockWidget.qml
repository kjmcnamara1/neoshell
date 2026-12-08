import QtQuick
import qs.services
import qs.theme

// Caps Lock: accent glyph while on; gone (not even on hover) while off.
BarWidget {
    shown: CapsLock.on

    BarText {
        glyph: true
        text: CapsLock.icon
        font.family: CapsLock.iconFont
        color: Theme.primary
    }
}
