pragma Singleton

import QtQuick
import Quickshell
import qs.config

// How neoshell runs a command in a terminal: `[launcher] terminal`, else
// $TERMINAL -e, else the first installed of a known list (the systemd unit
// usually has no $TERMINAL).
Singleton {
    readonly property var argv: {
        const c = Config.get("launcher.terminal", []);
        if (c.length > 0)
            return c;
        const t = Paths.env("TERMINAL", "");
        return t ? [t, "-e"] : ["sh", "-c", 'for t in xdg-terminal-exec ghostty kitty foot alacritty wezterm konsole gnome-terminal; do command -v "$t" >/dev/null || continue; case $t in xdg-terminal-exec) exec "$t" "$@";; wezterm) exec "$t" start -- "$@";; gnome-terminal) exec "$t" -- "$@";; *) exec "$t" -e "$@";; esac; done; echo "neoshell: no terminal found" >&2', "sh"];
    }

    // `term` overrides `argv` when non-empty.
    function run(cmd: var, term: var): void {
        Quickshell.execDetached((term && term.length > 0 ? term : argv).concat(cmd));
    }
}
