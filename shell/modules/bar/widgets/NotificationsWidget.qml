import QtQuick
import qs.services
import qs.theme

// Notification count + DND state; click/Enter toggles the history panel.
// Hidden while the daemon is off ([modules.notifications] enabled = false).
BarWidget {
    id: root

    shown: Notifs.enabled
    onTriggered: Notifs.historyOpen = !Notifs.historyOpen

    BarText {
        glyph: true
        // bell-off / bell-ring / bell-outline
        text: String.fromCodePoint(Notifs.dnd ? 0xF009B : (Notifs.popups.length > 0 ? 0xF009E : 0xF009C))
        color: Notifs.dnd ? Theme.warn : (Notifs.historyOpen ? Theme.accent : Theme.fg)
    }

    BarText {
        visible: Notifs.history.length > 0
        text: Notifs.history.length
    }
}
