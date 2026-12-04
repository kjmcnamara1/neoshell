import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.services

// IPC target `shell`: nsh shell version|reload|resetState|configError
Scope {
    id: root

    FileView {
        id: versionFile

        path: Paths.shellDir + "/VERSION"
    }

    IpcHandler {
        target: "shell"

        function version(): string {
            return versionFile.text().trim();
        }

        function reload(): void {
            Quickshell.reload(true);
        }

        function resetState(): void {
            ShellState.reset();
        }

        function configError(): string {
            return Config.error;
        }

        function configWarnings(): string {
            return Config.warnings.join("\n");
        }

        // Effective value as JSON, e.g. nsh shell configGet glass.alpha
        function configGet(path: string): string {
            return JSON.stringify(Config.get(path, null));
        }

        // Resolved theme token as JSON, e.g. nsh shell themeGet glass
        function themeGet(key: string): string {
            return JSON.stringify(key === "" ? Config.theme : Config.theme[key] ?? null);
        }
    }
}
