pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.theme
import "../modules/outputs/outputsedit.js" as E
import "../modules/outputs/outputsview.js" as V

// Monitor profiles through helpers/nsh-outputs (one helper run at a time,
// queued). `listing` is the helper's `list` JSON: {current, match, target,
// profiles: [{name, source, outputs}]}. The last applied profile is ShellState
// `outputsProfile`. When the set of screens changes and [modules.outputs]
// autoSwitch is on, the profile whose outputs equal the connected set is applied.
// nsh outputs toggle | apply <name> | cycle | save <name> | list
Singleton {
    id: root

    readonly property bool enabled: Config.get("modules.outputs.enabled", true)
    property var listing: ({
            current: [],
            match: "",
            target: "",
            profiles: []
        })
    property string lastError: ""
    property bool switcherOpen: false
    // `nsh outputs identify`: a numbered badge on every screen for a few seconds.
    property bool identifying: false
    // {connector: n} for connected outputs; n picks identifyColor(n).
    readonly property var identifyNumbers: V.identifyNumbers(listing.current)
    // The theme's non-grey colours, in order; cycles past seven outputs.
    readonly property var identifyPalette: [Theme.accent, Theme.primary, Theme.accent2, Theme.info, Theme.ok, Theme.warn, Theme.urgent]

    function identifyColor(n: int): color {
        return identifyPalette[(n - 1) % identifyPalette.length];
    }

    function identify(): void {
        refresh();
        identifying = true;
        identifyTimer.restart();
    }

    Timer {
        id: identifyTimer

        interval: Config.get("outputs.identifyMs", 3000)
        onTriggered: root.identifying = false
    }
    readonly property string active: ShellState.get("outputsProfile", "")
    readonly property var names: listing.profiles.map(p => p.name)
    readonly property string screenKey: Quickshell.screens.map(s => s.name).sort().join(",")
    property string lastScreenKey: ""
    property var queue: []
    property var running: null
    // Switcher edit mode is previewing through `niri msg output` (umbriel:
    // runtime config overrides): screen changes it causes must not auto-switch
    // (that would rewrite the generated outputs config).
    property bool previewing: false
    property var previewQueue: []
    // umbriel override keys the preview set; dropped when it ends, so the
    // config file applies again.
    property var previewKeys: []

    signal applied(string name)

    // args: helper argv; done(result) gets the parsed JSON (or {ok:false}).
    function run(args: var, done: var): void {
        queue = queue.concat([
            {
                args: args,
                done: done
            }
        ]);
        next();
    }

    function next(): void {
        if (running !== null || queue.length === 0)
            return;
        running = queue[0];
        queue = queue.slice(1);
        job.command = [Paths.helper("nsh-outputs")].concat(running.args);
        job.running = true;
    }

    function finished(text: string, code: int): void {
        const r = running;
        running = null;
        let res = null;
        const raw = code === 0 && (r.args[0] === "toml" || r.args[0] === "render");
        try {
            res = raw ? {
                ok: true,
                text: text
            } : JSON.parse(text);
        } catch (e) {
            res = {
                ok: false,
                error: "nsh-outputs: " + (text.trim() || "no output")
            };
        }
        if (res && res.ok === false) {
            lastError = res.error;
            console.warn("outputs:", res.error);
        } else if (r.args[0] !== "list") {
            lastError = "";
        }
        if (r.done)
            r.done(res || {});
        next();
    }

    // Run `niri msg output ...` argv lists in order (live preview only; the
    // change lasts until niri reloads its config).
    function preview(cmds: var): void {
        previewKeys = previewKeys.concat(E.unsetKeys(cmds).filter(k => previewKeys.indexOf(k) < 0));
        previewQueue = previewQueue.concat(cmds);
        nextPreview();
    }

    function nextPreview(): void {
        if (previewJob.running || previewQueue.length === 0)
            return;
        previewJob.command = previewQueue[0];
        previewQueue = previewQueue.slice(1);
        previewJob.running = true;
    }

    function refresh(): void {
        run(["list", "--prefer", active], res => {
            if (res.ok)
                root.listing = res;
        });
    }

    function apply(name: string): string {
        if (names.indexOf(name) < 0)
            return "error: no profile '" + name + "' (" + names.join(", ") + ")";
        run(["apply", name], res => {
            if (!res.ok)
                return;
            ShellState.set("outputsProfile", name);
            root.applied(name);
        });
        return "applying " + name;
    }

    // Profiles whose outputs are all connected, for cycle().
    readonly property var validNames: {
        const ids = listing.current.map(o => o.id);
        return listing.profiles.filter(p => p.outputs.length > 0 && p.outputs.every(o => ids.indexOf(o.id) >= 0)).map(p => p.name);
    }

    function cycle(): string {
        if (validNames.length === 0)
            return "error: no profile fits the connected outputs";
        return apply(validNames[(validNames.indexOf(active) + 1) % validNames.length]);
    }

    // outputs: an edited list (switcher edit mode); omit to save the live layout.
    // andApply: apply it once saved (edit mode), so the previewed layout is
    // written to the compositor config instead of reverting.
    function save(name: string, outputs: var, andApply: bool): string {
        if (!/^[A-Za-z0-9_-]+$/.test(name))
            return "error: profile names are letters, digits, - and _";
        if (andApply)
            holdPreview = true;
        run(["save", name].concat(outputs ? ["--outputs-json", JSON.stringify(outputs)] : []), res => {
            root.refresh();
            if (!andApply)
                return;
            if (!res.ok) {
                root.releasePreview();
                return;
            }
            // names is not refreshed yet, so skip apply()'s lookup
            root.run(["apply", name], r => {
                root.releasePreview(); // umbriel: drop the overrides only once the file has the layout
                if (!r.ok)
                    return;
                ShellState.set("outputsProfile", name);
                root.applied(name);
            });
        });
        return "saving " + name;
    }

    // True from an edit-mode save until its apply finishes: the preview's
    // umbriel overrides stay up meanwhile, so the screens don't jump back.
    property bool holdPreview: false

    function releasePreview(): void {
        holdPreview = false;
        if (previewKeys.length > 0 && !previewing) {
            preview(previewKeys.map(k => ["umbriel", "config", "unset", k]));
            previewKeys = [];
        }
    }

    function rename(name: string, to: string): string {
        if (!/^[A-Za-z0-9_-]+$/.test(to))
            return "error: profile names are letters, digits, - and _";
        run(["rename", name, "--to", to], res => {
            if (res.ok && name === root.active)
                ShellState.set("outputsProfile", to);
            root.refresh();
        });
        return "renaming " + name + " to " + to;
    }

    function remove(name: string): string {
        run(["delete", name], res => {
            if (res.ok && name === root.active)
                ShellState.set("outputsProfile", null);
            root.refresh();
        });
        return "deleting " + name;
    }

    // Copy a profile's TOML (for config.toml) to the clipboard.
    function yank(name: string): void {
        run(["toml", name], res => {
            if (res.ok)
                Quickshell.clipboardText = res.text;
        });
    }

    // Free name for "new from current": profile-1, profile-2, ...
    function freshName(): string {
        for (let i = 1; ; i++) {
            if (names.indexOf("profile-" + i) < 0)
                return "profile-" + i;
        }
    }

    function autoSwitch(): void {
        run(["match", "--prefer", active], res => {
            if (!res.ok || res.profile === "" || res.profile === root.active)
                return;
            console.info("outputs: screens changed, applying", res.profile);
            root.apply(res.profile);
            Quickshell.execDetached(["sh", "-c", "command -v notify-send >/dev/null && notify-send -a neoshell 'Monitor profile' \"$1\"", "sh", res.profile]);
        });
        refresh();
    }

    onScreenKeyChanged: screenTimer.restart()
    onPreviewingChanged: {
        if (previewing)
            return;
        previewSettle.restart();
        if (!holdPreview)
            releasePreview();
    }
    Component.onCompleted: {
        lastScreenKey = screenKey;
        if (enabled)
            refresh();
    }

    Timer {
        id: screenTimer

        interval: 1500
        onTriggered: {
            if (root.previewing || previewSettle.running)
                root.lastScreenKey = root.screenKey;
            if (root.screenKey === root.lastScreenKey)
                return;
            root.lastScreenKey = root.screenKey;
            if (root.enabled && Config.get("modules.outputs.autoSwitch", true))
                root.autoSwitch();
            else
                root.refresh();
        }
    }

    Process {
        id: job

        stdout: StdioCollector {
            id: out
        }
        onExited: code => root.finished(out.text, code)
    }

    // Screens that the preview (or its revert) turned on/off settle after it ends.
    Timer {
        id: previewSettle

        interval: 3000
    }

    Process {
        id: previewJob

        stderr: StdioCollector {
            id: previewErr
        }
        onExited: code => {
            if (code !== 0) {
                root.lastError = "preview: " + (previewErr.text.trim() || "output preview failed");
                console.warn("outputs:", root.lastError);
            }
            root.nextPreview();
        }
    }

    IpcHandler {
        target: "outputs"

        function toggle(): void {
            root.switcherOpen = !root.switcherOpen;
            if (root.switcherOpen)
                root.refresh();
        }

        function apply(profile: string): string {
            return root.apply(profile);
        }

        function cycle(): string {
            return root.cycle();
        }

        function identify(): void {
            root.identify();
        }

        function save(name: string): string {
            return root.save(name, null, false);
        }

        function list(): string {
            root.refresh();
            return JSON.stringify({
                active: root.active,
                match: root.listing.match,
                target: root.listing.target,
                profiles: root.names,
                error: root.lastError
            });
        }
    }
}
