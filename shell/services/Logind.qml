pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// logind events for the lockscreen (helpers/nsh-logind): PrepareForSleep,
// and Lock/Unlock of this session (`loginctl lock-session`). While `enabled`
// it holds a sleep delay inhibitor; the lock module sets `lockReady` once its
// surfaces are up, which releases it so the machine can sleep locked. Waking
// takes the inhibitor again. Only the lock module enables this.
Singleton {
    id: root

    property bool enabled: false
    property bool lockReady: false
    // Between PrepareForSleep true and false.
    property bool sleeping: false
    readonly property bool inhibiting: inhibitor.running

    signal sleepRequested
    signal woke
    signal lockRequested
    signal unlockRequested

    Process {
        id: watcher

        running: root.enabled
        command: [Paths.helper("nsh-logind"), "watch"]
        stdout: SplitParser {
            onRead: line => {
                const word = line.trim();
                if (word === "sleep") {
                    root.sleeping = true;
                    root.sleepRequested();
                } else if (word === "wake") {
                    root.sleeping = false;
                    root.woke();
                } else if (word === "lock") {
                    root.lockRequested();
                } else if (word === "unlock") {
                    root.unlockRequested();
                }
            }
        }
        onExited: (code, status) => {
            if (root.enabled)
                restart.start();
        }
    }

    Timer {
        id: restart

        interval: 2000
        onTriggered: watcher.running = Qt.binding(() => root.enabled)
    }

    // Held until the lock is up during a sleep; then logind may proceed.
    Process {
        id: inhibitor

        running: root.enabled && !(root.sleeping && root.lockReady)
        command: [Paths.helper("nsh-logind"), "inhibit"]
        // The helper holds the inhibitor until this pipe closes (shell exit/crash).
        stdinEnabled: true
        onRunningChanged: console.info("neoshell: sleep inhibitor " + (running ? "held" : "released"))
    }
}
