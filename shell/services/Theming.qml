pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// IPC target `theme`: named themes (state `theme`), from-wallpaper colours (state
// `themeFromWallpaper`; helpers/nsh-theme-wallpaper runs matugen on the focused
// output's wallpaper) and app templates (helpers/nsh-theme-render, only the ones
// listed in [theme] apply).
Singleton {
    id: root

    property string lastError: ""
    property string pendingImage: ""

    function generate(): void {
        const img = Wallpaper.focusedPath();
        if (img === "") {
            lastError = "from-wallpaper: no wallpaper to take colours from";
            console.warn("neoshell theme:", lastError);
            return;
        }
        pendingImage = img;
        gen.running = false;
        gen.running = true;
    }

    function renderTemplates(): void {
        if ((Config.get("theme.apply", []) || []).length > 0)
            renderTimer.restart();
    }

    Connections {
        target: Wallpaper

        function onPicked(output: string, path: string): void {
            if (Config.fromWallpaper && output === (Compositor.focusedOutput || output))
                genTimer.restart();
        }

        function onScannedChanged(): void {
            if (Config.fromWallpaper && Wallpaper.scanned)
                genTimer.restart();
        }
    }

    Connections {
        target: Config

        function onThemeChanged(): void {
            root.renderTemplates();
        }

        // Any route (IPC, carousel `t`, state edit) turning it on regenerates.
        function onFromWallpaperChanged(): void {
            if (Config.fromWallpaper)
                genTimer.restart();
        }
    }

    // Coalesce bursts (setAll emits once per output).
    Timer {
        id: genTimer

        interval: 50
        onTriggered: root.generate()
    }

    Timer {
        id: renderTimer

        interval: 300
        onTriggered: {
            render.running = false;
            render.running = true;
        }
    }

    Process {
        id: gen

        command: [Paths.helper("nsh-theme-wallpaper"), root.pendingImage, "--mode", String(Config.get("theme.wallpaperMode", "dark"))]
        stderr: StdioCollector {
            id: genErr
        }
        onExited: code => {
            if (code === 0) {
                root.lastError = "";
                Config.reload();
            } else {
                root.lastError = genErr.text.trim();
                console.warn("neoshell theme:", root.lastError);
            }
        }
    }

    Process {
        id: render

        command: [Paths.helper("nsh-theme-render"), "--theme", Config.themeOverride].concat(Config.fromWallpaper ? ["--from-wallpaper"] : [])
        stdout: StdioCollector {
            onStreamFinished: if (this.text.indexOf("FAIL") >= 0)
                console.warn("nsh-theme-render:", this.text.trim())
        }
    }

    IpcHandler {
        target: "theme"

        function set(name: string): string {
            if (Config.themes.indexOf(name) < 0)
                return "error: unknown theme '" + name + "' (" + Config.themes.join(", ") + ")";
            ShellState.set("theme", name);
            return "ok";
        }

        function fromWallpaper(on: bool): string {
            ShellState.set("themeFromWallpaper", on);
            return "ok";
        }

        function list(): string {
            return Config.themes.join("\n");
        }

        function current(): string {
            return Config.theme.name + (Config.fromWallpaper ? " +wallpaper" : "");
        }

        // Re-read config + theme, regenerate from-wallpaper colours, re-render templates.
        function reload(): void {
            if (Config.fromWallpaper)
                root.generate();
            else
                Config.reload();
            root.renderTemplates();
        }
    }
}
