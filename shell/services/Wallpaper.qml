pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import "wallpaper.js" as W

// Per-output wallpaper choice (state `wallpaper: {output: path}`), the image list
// for the carousel, and IPC target `wallpaper`. The layers that draw it live in
// modules/wallpaper and only run with [modules.wallpaper] enabled.
Singleton {
    id: root

    // {output name: absolute path}
    readonly property var chosen: ShellState.get("wallpaper", ({}))
    // Carousel order: theme backgrounds/, then [wallpaper] dirs (recursive).
    property var images: []
    property bool scanned: false
    property bool carouselOpen: false
    readonly property string home: Paths.home
    readonly property string themeBgDir: Config.theme.dir ? Config.theme.dir + "/backgrounds" : ""
    readonly property var dirs: (Config.get("wallpaper.dirs", []) || []).map(d => W.expandHome(String(d), home))
    readonly property string fallback: W.expandHome(String(Config.get("wallpaper.default", "")), home)
    readonly property var outputs: Quickshell.screens.map(s => s.name)

    // Emitted after any change made through set/setFor/next/random.
    signal picked(string output, string path)

    function pathFor(output: string): string {
        return W.resolve(chosen, output, fallback, images);
    }

    function focusedPath(): string {
        return pathFor(Compositor.focusedOutput || (outputs.length > 0 ? outputs[0] : ""));
    }

    function setOutputs(outs: var, path: string): void {
        if (path === "" || outs.length === 0)
            return;
        ShellState.set("wallpaper", W.assign(chosen, outs, path));
        for (const o of outs)
            picked(o, path);
    }

    function setAll(path: string): void {
        setOutputs(outputs, path);
    }

    function setFocused(path: string): void {
        const o = Compositor.focusedOutput || (outputs.length > 0 ? outputs[0] : "");
        setOutputs(o ? [o] : [], path);
    }

    function rescan(): void {
        scan.running = false;
        scan.running = true;
    }

    onThemeBgDirChanged: rescan()
    onDirsChanged: rescan()

    Process {
        id: scan

        command: ["find", "-L"].concat(root.themeBgDir ? [root.themeBgDir] : [], root.dirs, ["-type", "f"])
        stdout: StdioCollector {
            onStreamFinished: {
                root.images = W.order(this.text, root.themeBgDir, root.dirs);
                root.scanned = true;
            }
        }
    }

    IpcHandler {
        target: "wallpaper"

        function toggleCarousel(): void {
            if (!root.carouselOpen)
                root.rescan();
            root.carouselOpen = !root.carouselOpen;
        }

        // Every output.
        function set(path: string): string {
            const p = W.expandHome(path, root.home);
            if (!p.startsWith("/"))
                return "error: absolute path needed";
            root.setAll(p);
            return "ok";
        }

        function setFor(output: string, path: string): string {
            const p = W.expandHome(path, root.home);
            if (!p.startsWith("/"))
                return "error: absolute path needed";
            if (root.outputs.indexOf(output) < 0)
                return "error: unknown output " + output + " (" + root.outputs.join(", ") + ")";
            root.setOutputs([output], p);
            return "ok";
        }

        // Next image after the focused output's, on every output.
        function next(): string {
            const p = W.step(root.images, root.focusedPath(), 1);
            root.setAll(p);
            return p;
        }

        function random(): string {
            const p = W.pick(root.images, root.focusedPath(), Math.random());
            root.setAll(p);
            return p;
        }

        // JSON {output: path} as drawn now.
        function get(): string {
            const out = {};
            for (const o of root.outputs)
                out[o] = root.pathFor(o);
            return JSON.stringify(out);
        }

        function list(): string {
            return root.images.join("\n");
        }
    }
}
