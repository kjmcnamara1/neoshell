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
    // Set when state.json exists but cannot be read: saving would clobber it.
    property bool readOnly: false

    // A module asks the launcher to open in a provider mode (e.g. `colors` from
    // `nsh colorpicker history`) without holding a reference to it.
    signal launcherRequested(string mode)
    // The bar logo's right click; PowerMenu answers (when enabled).
    signal powerMenuRequested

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

    // Write now instead of at the debounce: the greeter quits its compositor
    // (and this process) right after launch, so a pending timer never fires.
    function saveNow(): void {
        saveTimer.stop();
        if (root.readOnly)
            console.warn("neoshell: state not saved (state.json unreadable)");
        else
            file.setText(JSON.stringify(root.data, null, 2) + "\n");
    }

    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", Paths.stateDir])

    FileView {
        id: file

        path: Paths.stateFile
        // Tiny file: load synchronously so no set() can run before it and be lost.
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            let parsed = null;
            try {
                parsed = JSON.parse(text() || "{}");
            } catch (e) {
                parsed = null;
            }
            if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
                console.warn("neoshell: state.json is not a JSON object; not saving over it");
                root.readOnly = true;
                return;
            }
            root.data = parsed;
        }
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("neoshell: cannot read state.json (" + FileViewError.toString(error) + "); not saving over it");
                root.readOnly = true;
            }
        }
    }

    Timer {
        id: saveTimer

        interval: 300
        onTriggered: root.saveNow()
    }
}
