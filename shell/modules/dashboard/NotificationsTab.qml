import QtQuick
import qs.services
import qs.modules.notifications

// Notification history (same list as the side panel). Inner: j/k, Enter default
// action, a actions, x dismiss, X clear group; D toggles DND at either level.
DashTab {
    id: root

    function leave(): void {
        list.closePicker();
    }

    function key(action: string, inner: bool): void {
        if (inner || action === "dnd")
            list.act(action, 1);
    }

    hints: [
        {
            action: "actions",
            label: "actions"
        },
        {
            action: "dismiss",
            label: "dismiss"
        },
        {
            action: "dnd",
            label: Notifs.dnd ? "DND off" : "DND on"
        }
    ]

    NotificationList {
        id: list

        anchors.fill: parent
        mode: "history"
        keyboard: root.inner
        entries: Notifs.history
    }
}
