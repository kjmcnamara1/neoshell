import QtQuick
import qs.theme

// Horizontal rule across the whole popup (reaches past the panel padding).
Item {
    property real bleed: Theme.popupPadding

    width: parent ? parent.width : 300
    height: 1

    Rectangle {
        x: -parent.bleed
        width: parent.width + 2 * parent.bleed
        height: 1
        color: Qt.alpha(Theme.fg, 0.1)
    }
}
