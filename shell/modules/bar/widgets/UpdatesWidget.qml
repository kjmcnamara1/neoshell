import QtQuick
import qs.services
import qs.theme

// Shown while updates are pending (pacman, AUR, mise); click lists them.
BarWidget {
    shown: Updates.count > 0

    popup: Component {
        UpdatesPopup {}
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(0xF06B0) // update
        color: Theme.primary
    }

    BarText {
        text: Updates.count
        color: Theme.primary
    }
}
