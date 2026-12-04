pragma ComponentBehavior: Bound

import QtQuick
import qs.theme

// Bottom hint row generated from the live key tables, so it cannot drift from
// the bindings. items: [{action: "down", label: "next"}, ...]. Toggle `expanded`
// on the "help" action to list every binding of the current mode.
Flow {
    id: root

    required property VimNavCore nav
    property var items: []
    property bool expanded: false
    readonly property var shown: expanded ? Object.keys(nav.tables[nav.mode] || {}).map(a => ({
                action: a,
                label: a.replace(/_/g, " ")
            })) : items

    function escapeMarkup(s: string): string {
        return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    spacing: 14

    Repeater {
        model: root.shown.filter(i => root.nav.hint(i.action) !== "")

        Text {
            required property var modelData

            text: "<b>" + root.escapeMarkup(root.nav.hint(modelData.action)) + "</b> " + root.escapeMarkup(modelData.label)
            textFormat: Text.StyledText
            color: Theme.muted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 2
        }
    }
}
