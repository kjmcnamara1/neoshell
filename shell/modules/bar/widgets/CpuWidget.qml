import QtQuick
import qs.services
import qs.theme

BarWidget {
    BarText {
        glyph: true
        text: String.fromCodePoint(0xF0EE0) // cpu_64_bit
        color: SysStats.cpu > 0.85 ? Theme.urgent : Theme.fg
    }

    BarText {
        text: Math.round(SysStats.cpu * 100) + "%"
    }
}
