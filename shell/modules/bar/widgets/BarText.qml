import QtQuick
import qs.theme

// Text in the bar's font, vertically centred in a Row. `glyph` sizes a Nerd Font icon.
Text {
    property bool glyph: false

    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    color: Theme.fg
    font.family: Theme.fontFamily
    font.pixelSize: glyph ? Theme.fontSize + 3 : Theme.fontSize
    elide: Text.ElideRight
}
