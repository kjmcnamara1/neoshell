import QtQuick
import qs.services
import qs.theme

// CPU % coloured by `[bar] cpuWarn/cpuUrgent`; click: graph + process list.
BarWidget {
    id: root

    readonly property string level: SysStats.level("cpu", SysStats.cpu)
    readonly property color levelColor: level === "urgent" ? Theme.urgent : level === "warn" ? Theme.warn : Theme.fg

    popup: Component {
        ProcessPopup {
            kind: "cpu"
        }
    }

    BarText {
        glyph: true
        text: String.fromCodePoint(0xF0EE0) // cpu-64-bit
        color: root.levelColor
    }

    BarText {
        text: Math.round(SysStats.cpu * 100) + "%"
        color: root.levelColor
    }
}
