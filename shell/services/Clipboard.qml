pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Clipboard history (cliphist). Records with `wl-paste --watch nsh-clip-store`
// (text and images) while [modules.clipboard] enabled and not paused; browsing
// is the launcher's `;` provider (helpers/nsh-clip), which works either way.
// Inert, with one warning, when cliphist is not on PATH.
// nsh clipboard toggle | clear | pause <true|false>
Singleton {
    id: root

    readonly property bool enabled: Config.get("modules.clipboard.enabled", false)
    readonly property bool paused: ShellState.get("clipboardPaused", false)
    readonly property int maxItems: Config.get("clipboard.maxItems", 750)
    readonly property string dbPath: {
        const p = Config.get("clipboard.dbPath", "");
        return p.startsWith("~/") ? Paths.home + p.slice(1) : p;
    }
    readonly property string thumbDir: Paths.cacheDir + "/clipboard"

    property string cliphist: "" // resolved path; "" until found
    readonly property bool available: cliphist !== ""
    readonly property bool recording: enabled && !paused && available

    // nsh-clip argv (env carries cliphist and the db), or null when unavailable.
    readonly property var helper: available ? ["env", "NSH_CLIPHIST=" + cliphist, "NSH_CLIP_DB=" + dbPath, "NSH_CLIP_THUMBS=" + thumbDir, Paths.helper("nsh-clip")] : null

    property var thumbs: ({}) // thumb file name -> file URL once decoded
    readonly property var pending: ({
            queue: []
        }) // mutated in place: no notifications

    signal toggleRequested

    function wipe(): void {
        if (helper)
            Quickshell.execDetached(helper.concat(["wipe"]));
        forgetThumbs();
    }

    function forgetThumbs(): void {
        thumbs = {};
    }

    // Decode an image entry into thumbDir; `thumbs[name]` appears when done.
    function requestThumb(name: string, clipId: string): void {
        if (!helper || thumbs[name] || pending.queue.some(t => t.name === name))
            return;
        pending.queue.push({
            name: name,
            clipId: clipId
        });
        nextThumb();
    }

    function nextThumb(): void {
        if (thumbProc.running || pending.queue.length === 0)
            return;
        const t = pending.queue[0];
        thumbProc.command = helper.concat(["thumb", t.clipId, thumbDir + "/" + t.name]);
        thumbProc.running = true;
    }

    function syncRecording(): void {
        for (const w of [textWatch, imageWatch]) {
            if (recording && !w.running) {
                w.failures = 0;
                w.start();
            } else if (!recording) {
                w.restart.stop();
                w.running = false;
            }
        }
    }

    onRecordingChanged: syncRecording()
    onMaxItemsChanged: if (recording) {
        // Restart the watchers so the store filter sees the new limit.
        for (const w of [textWatch, imageWatch])
            w.running = false;
    }

    Process {
        command: ["sh", "-c", "command -v cliphist"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.cliphist = this.text.trim();
                if (!root.available)
                    console.warn("clipboard: cliphist not found on PATH; clipboard history is off");
            }
        }
    }

    Process {
        id: thumbProc

        onExited: code => {
            const t = root.pending.queue.shift();
            if (code === 0) {
                const next = Object.assign({}, root.thumbs);
                next[t.name] = "file://" + root.thumbDir + "/" + t.name;
                root.thumbs = next;
            } else {
                console.warn("clipboard: decoding thumbnail", t.clipId, "failed");
            }
            root.nextThumb();
        }
    }

    component Watch: Process {
        id: w

        required property string type
        property int failures: 0
        property real startedAt: 0
        readonly property Timer restart: Timer {
            onTriggered: if (root.recording)
                w.start()
        }

        function start(): void {
            environment = {
                NSH_CLIPHIST: root.cliphist,
                NSH_CLIP_DB: root.dbPath,
                NSH_CLIP_MAX: String(root.maxItems),
                // Skip the selection already there at start (see nsh-clip-store).
                NSH_CLIP_SKIP_UNTIL: String(Date.now() + 1000)
            };
            running = true;
        }

        command: ["wl-paste", "--type", type, "--watch", Paths.helper("nsh-clip-store")]
        onStarted: startedAt = Date.now()
        onExited: code => {
            if (!root.recording)
                return;
            // A watcher that ran a while had a one-off exit: retry fast.
            failures = Date.now() - startedAt > 30000 ? 1 : failures + 1;
            restart.interval = Math.min(1000 * Math.pow(2, failures - 1), 60000);
            console.warn("clipboard: wl-paste", type, "watcher exited (" + code + "), restarting in", restart.interval / 1000, "s");
            restart.start();
        }
    }

    Watch {
        id: textWatch

        type: "text"
    }

    Watch {
        id: imageWatch

        type: "image"
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            root.toggleRequested();
        }

        function clear(): void {
            root.wipe();
        }

        function pause(on: bool): void {
            ShellState.set("clipboardPaused", on);
        }
    }
}
