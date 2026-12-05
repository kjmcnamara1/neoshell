import QtQuick
import qs.theme

// Section heading in a bar popup: a hairline divider across the whole popup
// (unless `first`), then a small muted caption.
Column {
    property string text: ""
    property bool first: false
    property real bleed: 12 // the popup panel's padding

    width: parent ? parent.width : 300
    topPadding: first ? 0 : 4
    spacing: 4

    Rectangle {
        visible: !parent.first
        x: -parent.bleed
        width: parent.width + 2 * parent.bleed
        height: 1
        color: Qt.alpha(Theme.fg, 0.1)
    }

    PopupText {
        text: parent.text
        size: -2
        color: Theme.muted
        font.bold: true
        visible: text !== ""
    }
}
