pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Runtime choices made through IPC/UI (theme, wallpaper, DND, ...). Never config:
// the shell does not write config.toml. Persisted to Paths.stateFile.
Singleton {
    id: root

    property var data: ({})
    property bool loaded: false

    function get(key: string, fallback: var): var {
        return Object.prototype.hasOwnProperty.call(data, key) ? data[key] : fallback;
    }

    function set(key: string, value: var): void {
        const next = Object.assign({}, data);
        if (value === undefined || value === null)
            delete next[key];
        else
            next[key] = value;
        data = next;
        saveTimer.restart();
    }

    function reset(): void {
        data = {};
        saveTimer.restart();
    }

    FileView {
        id: file

        path: Paths.stateFile
        printErrors: false
        onLoaded: {
            try {
                root.data = JSON.parse(text() || "{}");
            } catch (e) {
                console.warn("neoshell: state.json unreadable, starting empty:", e);
                root.data = {};
            }
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }

    Timer {
        id: saveTimer

        interval: 300
        onTriggered: {
            mkdir.running = true;
        }
    }

    Process {
        id: mkdir

        command: ["mkdir", "-p", Paths.stateDir]
        onExited: file.setText(JSON.stringify(root.data, null, 2) + "\n")
    }
}
