import QtQuick
import qs.services
import qs.theme

// Hidden with nothing unread (muted bell on hover); bell + unread count when
// notifications arrived since the centre was last opened; silenced bell under
// DND. Click toggles the notification centre; right click toggles DND.
// Hidden while the daemon is off ([modules.notifications] enabled = false).
BarWidget {
    id: root

    shown: Notifs.enabled
    idle: !Notifs.dnd && Notifs.unread === 0 && !Notifs.historyOpen
    onTriggered: Notifs.historyOpen = !Notifs.historyOpen
    onRightClicked: Notifs.setDnd(!Notifs.dnd)

    BarText {
        glyph: true
        // bell-off / bell-badge / bell-outline
        text: String.fromCodePoint(Notifs.dnd ? 0xF009B : Notifs.unread > 0 ? 0xF116B : 0xF009C)
        color: root.idle ? root.tint : Notifs.dnd ? Theme.warn : Theme.primary
    }

    BarText {
        visible: Notifs.unread > 0
        text: Notifs.unread
        color: Notifs.dnd ? Theme.warn : Theme.primary
    }
}
