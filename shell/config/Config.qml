pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.services

// All user options, from ~/.config/neoshell/config.toml merged over
// shell/config/defaults.toml by helpers/nsh-config (QML has no TOML parser).
// On a bad file the previous good values stay and `error` is set.
Singleton {
    id: root

    property string error: ""
    property var warnings: []
    property var data: ({})
    property var theme: ({})
    // Runtime theme choice (nsh theme set) beats theme.name from config.
    readonly property string themeOverride: ShellState.get("theme", "")
    // From-wallpaper mode (nsh theme fromWallpaper): colours from the generated
    // `wallpaper` theme over the named one.
    readonly property bool fromWallpaper: ShellState.get("themeFromWallpaper", false) === true
    // Every theme name nsh-config can find (nsh theme list).
    property var themes: []
    property bool reloadQueued: false

    // Dot-path lookup: get("glass.alpha", 0.5).
    function get(path: string, fallback: var): var {
        let v = data;
        for (const part of path.split(".")) {
            if (v === undefined || v === null || typeof v !== "object" || !(part in v))
                return fallback;
            v = v[part];
        }
        return v;
    }

    function reload(): void {
        if (proc.running) {
            reloadQueued = true;
            return;
        }
        proc.running = true;
    }

    function apply(text: string): void {
        let out;
        try {
            out = JSON.parse(text);
        } catch (e) {
            error = "nsh-config produced invalid output: " + text.slice(0, 200);
            return;
        }
        if (out.ok) {
            data = out.config;
            theme = out.theme;
            themes = out.themes || [];
            warnings = out.warnings;
            error = "";
            for (const w of out.warnings)
                console.warn("neoshell config:", w);
        } else {
            error = out.error;
            console.warn("neoshell config error:", out.error);
        }
    }

    // Deferred: the handler runs before proc's command binding sees the new value.
    onThemeOverrideChanged: Qt.callLater(reload)
    onFromWallpaperChanged: Qt.callLater(reload)
    Component.onCompleted: reload()

    Process {
        id: proc

        command: [Paths.helper("nsh-config"), "--theme", root.themeOverride].concat(root.fromWallpaper ? ["--from-wallpaper"] : [])
        stdout: StdioCollector {
            onStreamFinished: root.apply(this.text)
        }
        // A reload requested mid-run starts once this process is gone; if this
        // run's (now stale) output is dropped by the restart, nothing is lost.
        onExited: if (root.reloadQueued) {
            root.reloadQueued = false;
            Qt.callLater(root.reload);
        }
        stderr: StdioCollector {
            onStreamFinished: if (this.text.trim() !== "")
                console.warn("nsh-config stderr:", this.text)
        }
    }

    // FileView only watches a file that exists, so while config.toml is missing
    // poll for it; once it loads, the watch takes over (edits + atomic renames).
    FileView {
        id: configWatch

        property bool missing: false

        path: Paths.configFile
        watchChanges: true
        printErrors: false
        onFileChanged: {
            root.reload();
            reload();
        }
        onLoaded: {
            if (missing) {
                missing = false;
                root.reload();
            }
        }
        onLoadFailed: missing = true
    }

    Timer {
        interval: 2000
        repeat: true
        running: configWatch.missing
        onTriggered: configWatch.reload()
    }

    FileView {
        path: root.theme.dir ? root.theme.dir + "/theme.toml" : ""
        watchChanges: true
        printErrors: false
        onFileChanged: root.reload()
    }
}
