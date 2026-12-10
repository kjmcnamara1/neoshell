import QtQuick
import qs.services
import qs.theme

// Keyboard shortcuts inhibited for the focused window (manual passthrough
// toggled by the compositor's escape hatch, mirrored in Compositor):
// accent keyboard while active; gone (not even on hover) while not,
// like `capslock`.
BarWidget {
    shown: Compositor.shortcutsInhibited

    BarText {
        glyph: true
        text: String.fromCodePoint(0xF030C) // keyboard
        color: Theme.accent2
    }
}
