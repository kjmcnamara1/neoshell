pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.components
import qs.services

// `I` in the profile switcher (or `nsh outputs identify`): each screen shows
// its port and number, top right like the switcher's badges, in the colour
// the switcher uses for it, for [outputs] identifyMs.
Scope {
    Variants {
        model: Quickshell.screens

        GlassWindow {
            id: win

            required property ShellScreen modelData
            readonly property int number: Outputs.identifyNumbers[modelData.name] || 0

            module: "outputs-identify"
            glass: card
            visible: Outputs.identifying && number > 0
            screen: modelData
            anchors.top: true
            anchors.right: true
            margins.top: 64 // qmllint disable missing-property
            margins.right: 32 // qmllint disable missing-property
            implicitWidth: card.width
            implicitHeight: card.height
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {} // click-through

            GlassPanel {
                id: card

                width: row.implicitWidth + 2 * 20
                height: 120

                Row {
                    id: row

                    anchors.centerIn: parent
                    spacing: 18

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.modelData.name
                        color: Theme.info
                        font.family: Theme.fontFamily
                        font.pixelSize: 34
                    }

                    Rectangle {
                        width: 84
                        height: 84
                        radius: 42
                        color: Outputs.identifyColor(Math.max(1, win.number))

                        Text {
                            anchors.centerIn: parent
                            text: win.number
                            color: Theme.bg
                            font.family: Theme.fontFamily
                            font.pixelSize: 52
                            font.bold: true
                        }
                    }
                }
            }
        }
    }
}
