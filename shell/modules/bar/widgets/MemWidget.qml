import QtQuick
import qs.services
import qs.theme

BarWidget {
    BarText {
        glyph: true
        text: String.fromCodePoint(0xF035B) // memory
        color: SysStats.mem > 0.9 ? Theme.urgent : Theme.fg
    }

    BarText {
        text: Math.round(SysStats.mem * 100) + "%"
    }
}
