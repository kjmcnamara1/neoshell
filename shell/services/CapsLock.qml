pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.theme

// Caps Lock state from the keyboard LEDs (helpers/nsh-capslock). `toggled`
// fires on changes only, not on the first read.
Singleton {
    id: root

    property bool on: false
    property bool known: false

    // [osd] capslockIcon: a Nerd Font glyph for both states, or "" for DMS's
    // icons (Material Symbols shift_lock / shift_lock_off). Draw in `iconFont`.
    readonly property string glyph: Config.get("osd.capslockIcon", "")
    readonly property string icon: glyph !== "" ? glyph : String.fromCodePoint(on ? 0xF7AE : 0xF483)
    readonly property string iconFont: glyph !== "" ? Theme.fontFamily : fontLoader.name

    signal toggled(on: bool)

    property FontLoader fontLoader: FontLoader {
        source: Qt.resolvedUrl("../assets/fonts/MaterialSymbolsRounded-capslock.ttf")
    }

    Process {
        id: watcher

        running: true
        command: [Paths.helper("nsh-capslock")]
        stdout: SplitParser {
            onRead: line => {
                const now = line.trim() === "1";
                const changed = root.known && now !== root.on;
                root.on = now;
                root.known = true;
                if (changed)
                    root.toggled(now);
            }
        }
        onExited: restart.start()
    }

    Timer {
        id: restart

        interval: 2000
        onTriggered: watcher.running = true
    }
}
