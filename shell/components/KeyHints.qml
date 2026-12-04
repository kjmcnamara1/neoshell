pragma ComponentBehavior: Bound

import QtQuick
import qs.theme

// Bottom hint row generated from the live key tables, so it cannot drift from
// the bindings. items: [{action: "down", label: "next"}, ...]
Flow {
    id: root

    required property VimNavCore nav
    property var items: []

    spacing: 14

    Repeater {
        model: root.items.filter(i => root.nav.hint(i.action) !== "")

        Text {
            required property var modelData

            text: "<b>" + root.nav.hint(modelData.action) + "</b> " + modelData.label
            textFormat: Text.StyledText
            color: Theme.muted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 2
        }
    }
}
