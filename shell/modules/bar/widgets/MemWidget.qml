import QtQuick
import qs.services
import qs.theme

// Used RAM in GiB coloured by `[bar] memWarn/memUrgent`; click: graph, swap
// and process list.
BarWidget {
    id: root

    readonly property string level: SysStats.level("mem", SysStats.mem)
    readonly property color levelColor: level === "urgent" ? Theme.urgent : level === "warn" ? Theme.warn : Theme.fg

    popup: Component {
        ProcessPopup {
            kind: "mem"
        }
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(0xF035B) // memory
        color: root.levelColor
    }

    BarText {
        text: SysStats.gib(SysStats.memory.used) + "G"
        color: root.levelColor
    }
}
