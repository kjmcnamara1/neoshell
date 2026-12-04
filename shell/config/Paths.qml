pragma Singleton

import QtQuick
import Quickshell

// Every filesystem location neoshell uses. NEOSHELL_*_DIR env vars override the
// XDG defaults (tests, nested dev sessions).
Singleton {
    id: root

    readonly property string home: env("HOME", "/tmp")
    readonly property string configDir: env("NEOSHELL_CONFIG_DIR", env("XDG_CONFIG_HOME", home + "/.config") + "/neoshell")
    readonly property string configFile: configDir + "/config.toml"
    readonly property string stateDir: env("NEOSHELL_STATE_DIR", env("XDG_STATE_HOME", home + "/.local/state") + "/neoshell")
    readonly property string stateFile: stateDir + "/state.json"
    readonly property string cacheDir: env("NEOSHELL_CACHE_DIR", env("XDG_CACHE_HOME", home + "/.cache") + "/neoshell")
    readonly property string shellDir: Quickshell.shellDir.replace(/\/$/, "")
    readonly property string repoDir: shellDir.replace(/\/[^/]+$/, "")
    readonly property string helpersDir: repoDir + "/helpers"
    readonly property list<string> themesDirs: [configDir + "/themes", repoDir + "/themes"]

    function env(name: string, fallback: string): string {
        const v = Quickshell.env(name);
        return (v === undefined || v === null || v === "") ? fallback : String(v);
    }

    function helper(name: string): string {
        return helpersDir + "/" + name;
    }
}
