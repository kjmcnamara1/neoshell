import QtQuick
import qs.theme

// Dashboard text in the theme font; `size` is relative to Theme.fontSize.
Text {
    property real size: 0

    color: Theme.fg
    elide: Text.ElideRight
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize + size
}
