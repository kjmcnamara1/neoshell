pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import "../../services/notifs.js" as N

// Reusable notification list: the history panel and the popup stack use it,
// and the dashboard can embed it (shortcut: the M7 dashboard merge embeds
// `NotificationList { mode: "history"; entries: Notifs.history }`).
// Keys: feed VimNav action names to act(); call closePicker() on Esc first.
ListView {
    id: root

    property var entries: []
    property string mode: "history" // "history" (grouped, forget) | "popup"
    property bool keyboard: false // show the selection
    property int pickerIndex: -1
    property real now: Date.now()
    readonly property var rows: mode === "history" ? N.ordered(entries) : entries
    readonly property var current: rows.length > 0 ? rows[N.clamp(currentIndex, rows.length)] : null

    function select(i: int): void {
        currentIndex = N.clamp(i, rows.length);
        pickerIndex = -1;
    }

    function invoke(rec: var, actionId: string): void {
        if (actionId !== "")
            Notifs.invoke(rec.key, actionId);
        else if (mode === "popup")
            Notifs.hidePopup(rec.key); // nothing to run: clicking just clears it
    }

    // Removing a row resets the model (and currentIndex); keep the position.
    function keepIndex(): void {
        const i = currentIndex;
        Qt.callLater(() => root.select(i));
    }

    function dismiss(rec: var): void {
        keepIndex();
        if (mode === "history")
            Notifs.forget(rec.key);
        else
            Notifs.dismissPopup(rec.key);
    }

    // True when it consumed Esc (closing the action picker).
    function closePicker(): bool {
        if (pickerIndex < 0)
            return false;
        pickerIndex = -1;
        return true;
    }

    function act(name: string, count: int): void {
        const n = Math.max(1, count);
        const rec = current;
        if (name === "dnd") {
            Notifs.setDnd(!Notifs.dnd);
            return;
        }
        if (!rec)
            return;
        if (pickerIndex >= 0) {
            const k = rec.actions.length;
            if (name === "down")
                pickerIndex = N.clamp(pickerIndex + n, k);
            else if (name === "up")
                pickerIndex = N.clamp(pickerIndex - n, k);
            else if (name === "activate" && k > 0) {
                const id = rec.actions[N.clamp(pickerIndex, k)].id;
                pickerIndex = -1;
                invoke(rec, id);
            }
            return;
        }
        if (name === "down")
            select(currentIndex + n);
        else if (name === "up")
            select(currentIndex - n);
        else if (name === "half_down")
            select(currentIndex + 5 * n);
        else if (name === "half_up")
            select(currentIndex - 5 * n);
        else if (name === "first")
            select(0);
        else if (name === "last")
            select(rows.length - 1);
        else if (name === "activate")
            invoke(rec, N.defaultAction(rec));
        else if (name === "actions" && rec.actions.length > 0 && Notifs.hasLive(rec.key))
            pickerIndex = 0;
        else if (name === "dismiss")
            dismiss(rec);
        else if (name === "wipe") {
            keepIndex();
            if (mode === "history")
                Notifs.forgetApp(rec.app);
            else
                Notifs.dismissPopupsOf(rec.app);
        }
    }

    clip: true
    spacing: 6
    model: rows
    boundsBehavior: Flickable.StopAtBounds
    highlightMoveDuration: 0
    highlight: Item {} // the view only follows currentIndex with a highlight item
    onCountChanged: currentIndex = N.clamp(currentIndex, count)

    Timer {
        interval: 30000
        running: root.visible
        repeat: true
        onTriggered: root.now = Date.now()
    }

    delegate: NotificationCard {
        id: card

        required property var modelData
        required property int index

        rec: modelData
        width: ListView.view.width
        now: root.now
        selected: root.keyboard && index === root.currentIndex
        pickerIndex: selected ? root.pickerIndex : -1
        showApp: root.mode === "popup"
        showHeader: root.mode === "history" && (index === 0 || (root.rows[index - 1] || {}).app !== modelData.app)
        groupSize: showHeader ? N.groupCount(root.rows, modelData.app) : 1
        onClicked: root.invoke(modelData, N.defaultAction(modelData))
        onDismissed: root.dismiss(modelData)
        onActionClicked: id => root.invoke(modelData, id)
    }
}
