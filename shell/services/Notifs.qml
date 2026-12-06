pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.config
import "notifs.js" as N

// Notification daemon (org.freedesktop.Notifications) + persisted history.
// The D-Bus server exists only while [modules.notifications] enabled: only one
// daemon may own the name (DMS owns it today). History, DND and the panel work
// either way. Logic lives in notifs.js.
// nsh notifications toggleHistory | focus | dismissAll | dnd <bool> | toggleDnd
Singleton {
    id: root

    readonly property bool enabled: Config.get("modules.notifications.enabled", false)
    readonly property bool dnd: ShellState.get("dnd", false)
    readonly property int historyLimit: Config.get("notifications.historyLimit", 200)
    readonly property var timeouts: {
        const t = Config.get("notifications.timeout", 5000);
        return {
            normal: t,
            low: t
        };
    }

    property var history: [] // records (notifs.js), newest first
    property var popups: [] // records currently shown as popups, newest first
    property bool historyOpen: false
    property int unread: 0 // arrived since the centre was last open (bar badge)
    property bool popupFocus: false // `nsh notifications focus`: keys on the popups
    property bool popupHovered: false // set by the popup window; pauses expiry
    property var countdown: [] // [{key, left}] ms until each popup hides; 0 = sticky
    // Live Notification objects by record key, mutated in place; `liveRev`
    // bumps on change so bindings can re-read it.
    readonly property var live: ({})
    property int liveRev: 0

    function hasLive(key: string): bool {
        return liveRev >= 0 && live[key] !== undefined;
    }

    function setDnd(on: bool): void {
        ShellState.set("dnd", on ? true : null);
    }

    function invoke(key: string, actionId: string): void {
        const n = live[key];
        if (!n)
            return;
        const a = (n.actions || []).find(x => x.identifier === actionId);
        if (a)
            a.invoke(); // the server dismisses non-resident notifications
        hidePopup(key);
    }

    function hidePopup(key: string): void {
        popups = popups.filter(r => r.key !== key);
        countdown = countdown.filter(p => p.key !== key);
        if (popups.length === 0)
            popupFocus = false;
    }

    // From a popup: closes it (and the live notification); history keeps it.
    function dismissPopup(key: string): void {
        const n = live[key];
        hidePopup(key);
        if (n)
            n.dismiss();
    }

    // From history: forgets it (and closes it if still live).
    function forget(key: string): void {
        dismissPopup(key);
        history = N.remove(history, key);
        save();
    }

    function forgetApp(app: string): void {
        for (const r of history.filter(r => r.app === app))
            dismissPopup(r.key);
        history = N.removeApp(history, app);
        save();
    }

    function dismissPopupsOf(app: string): void {
        for (const r of popups.filter(r => r.app === app))
            dismissPopup(r.key);
    }

    function dismissAll(): void {
        for (const r of popups.slice())
            dismissPopup(r.key);
    }

    function receive(n: Notification): void {
        n.tracked = true;
        const rec = N.record(n, Date.now());
        live[rec.key] = n;
        liveRev++;
        n.closed.connect(() => {
            delete root.live[rec.key];
            root.liveRev++;
            root.hidePopup(rec.key);
        });
        history = N.add(history, rec, historyLimit);
        if (!historyOpen)
            unread++;
        save();
        if (N.shouldPopup(rec.urgency, dnd)) {
            popups = [rec].concat(popups);
            countdown = countdown.concat([
                {
                    key: rec.key,
                    left: N.timeoutFor(rec.urgency, n.expireTimeout, timeouts)
                }
            ]);
        }
    }

    onHistoryOpenChanged: {
        if (historyOpen)
            unread = 0;
    }

    function save(): void {
        saveTimer.restart();
    }

    Timer {
        interval: 250
        repeat: true
        running: root.countdown.length > 0
        onTriggered: {
            const r = N.tick(root.countdown, interval, root.popupHovered || root.popupFocus);
            if (r.left !== root.countdown)
                root.countdown = r.left;
            for (const key of r.expired)
                root.hidePopup(key);
        }
    }

    LazyLoader {
        active: root.enabled

        NotificationServer {
            keepOnReload: false
            persistenceSupported: true
            actionsSupported: true
            imageSupported: true
            bodySupported: true
            bodyMarkupSupported: true
            bodyHyperlinksSupported: false
            bodyImagesSupported: false
            onNotification: n => root.receive(n)
        }
    }

    FileView {
        id: file

        path: Paths.stateDir + "/notifications.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: root.history = N.parse(text(), root.historyLimit)
    }

    Timer {
        id: saveTimer

        interval: 500
        onTriggered: file.setText(N.serialize(root.history))
    }

    IpcHandler {
        target: "notifications"

        function toggleHistory(): void {
            root.historyOpen = !root.historyOpen;
        }

        function focus(): void {
            if (root.popups.length > 0) {
                root.historyOpen = false;
                root.popupFocus = true;
            }
        }

        function dismissAll(): void {
            root.dismissAll();
        }

        function dnd(on: bool): void {
            root.setDnd(on);
        }

        function toggleDnd(): void {
            root.setDnd(!root.dnd);
        }

        // Diagnostics: JSON {enabled, dnd, historyOpen, history, popups}.
        function status(): string {
            return JSON.stringify({
                enabled: root.enabled,
                dnd: root.dnd,
                historyOpen: root.historyOpen,
                history: root.history.length,
                popups: root.popups.length
            });
        }
    }
}
