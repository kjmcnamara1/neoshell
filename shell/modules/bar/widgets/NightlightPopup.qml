pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme

// Screen temperature. Rows (j/k): the temperature bar (h/l ±100 K, which
// switches to manual; Enter toggles) and the auto/manual/off buttons (h/l pick
// a mode and apply it). Auto uses the location chosen in the weather popup.
BarPopup {
    id: root

    readonly property var modes: ["auto", "manual", "off"]
    readonly property int activeIdx: Math.max(0, modes.indexOf(Gamma.mode))
    readonly property int shownTemp: Gamma.current
    property int sel: activeIdx // selected button

    function activate(i: int): void {
        if (i === 0)
            Gamma.toggle();
        else
            Gamma.setMode(modes[sel]);
    }

    function adjust(i: int, delta: int): void {
        if (i === 0) {
            Gamma.setTemp(Gamma.current + 100 * delta);
        } else if (i === 1) {
            sel = Math.max(0, Math.min(modes.length - 1, sel + delta));
            Gamma.setMode(modes[sel]);
        }
    }

    function key(name: string, times: int): bool {
        if ((name !== "volume_up" && name !== "volume_down"))
            return false;
        Gamma.setTemp(Gamma.current + (name === "volume_up" ? 100 : -100) * times);
        return true;
    }

    onActiveIdxChanged: sel = activeIdx

    width: Theme.s(340)
    count: 2
    hints: {
        return [
            {
                action: "down",
                label: "move"
            }
        ].concat([
            {
                action: "left",
                label: current === 0 ? "±100 K" : "mode"
            },
            {
                action: "activate",
                label: current === 0 ? "toggle" : "apply " + modes[sel]
            }
        ], current === 0 ? [
            {
                action: "volume_up",
                label: "+100 K"
            },
            {
                action: "volume_down",
                label: "−100 K"
            }
        ] : [], [
            {
                action: "close",
                label: "close"
            }
        ]);
    }

    PopupHeader {
        glyph: String.fromCodePoint(Gamma.mode === "manual" ? 0xF0594 : Gamma.mode === "auto" ? 0xF050E : 0xF0599)
        glyphColor: Gamma.problem !== "" ? Theme.urgent : Gamma.mode === "off" || Gamma.mode === "unavailable" ? Theme.muted : Theme.primary
        title: "Screen Temperature"
        status: Gamma.problem !== "" ? "Not applied: " + Gamma.problem : Gamma.mode === "auto" ? Gamma.autoSource : Gamma.mode === "manual" ? "Manual" : Gamma.mode === "off" ? "Off" : "wlsunset not found"
        statusColor: Gamma.problem !== "" ? Theme.urgent : Theme.muted
        rightText: Gamma.mode === "off" || Gamma.mode === "unavailable" ? "—" : root.shownTemp + " K"
        rightSize: Theme.fontSize
    }

    Item {
        width: parent.width
        height: Theme.s(44)

        Rectangle {
            x: -Theme.popupPadding
            width: parent.width + 2 * Theme.popupPadding
            height: parent.height
            color: Qt.alpha(Theme.primary, root.current === 0 ? 0.2 : 0)
        }

        Rectangle {
            id: track

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: Theme.s(10)
            height: Theme.s(8)
            radius: height / 2
            color: Qt.alpha(Theme.fg, 0.15)

            Rectangle {
                width: parent.width * (Gamma.current - 1000) / 5500
                height: parent.height
                radius: parent.radius
                color: Gamma.mode === "manual" ? Theme.primary : Theme.muted
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => {
                    root.current = 0;
                    Gamma.setTemp(Math.round((1000 + Math.max(0, Math.min(1, (mouse.x - 8) / track.width)) * 5500) / 100) * 100);
                }
                onPositionChanged: mouse => {
                    if (pressed)
                        Gamma.setTemp(Math.round((1000 + Math.max(0, Math.min(1, (mouse.x - 8) / track.width)) * 5500) / 100) * 100);
                }
            }
        }

        PopupText {
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.s(4)
            text: "1000 K"
            color: Theme.muted
            size: -2
        }

        PopupText {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.s(4)
            text: "6500 K"
            color: Theme.muted
            size: -2
        }
    }

    Row {
        id: buttons

        width: root.width
        spacing: Theme.s(8)

        Repeater {
            model: root.modes

            Rectangle {
                id: tile

                required property string modelData
                required property int index
                readonly property bool active: Gamma.mode === modelData

                width: (buttons.width - buttons.spacing * (root.modes.length - 1)) / root.modes.length
                height: Theme.s(64)
                radius: Theme.radius - 4
                color: Qt.alpha(active ? Theme.primary : Theme.overlay, active ? 0.25 : tileMouse.containsMouse ? 0.4 : 0.25)
                border.width: 1
                border.color: root.sel === index ? Theme.primary : Qt.alpha(Theme.fg, Theme.glassBorder)

                Column {
                    anchors.centerIn: parent
                    spacing: 2

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: String.fromCodePoint(tile.modelData === "auto" ? 0xF050E : tile.modelData === "manual" ? 0xF0594 : 0xF0425)
                        color: tile.active ? Theme.primary : Theme.fg
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize + 9
                    }

                    PopupText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tile.modelData[0].toUpperCase() + tile.modelData.slice(1)
                        color: tile.active ? Theme.primary : Theme.muted
                        size: -2
                    }
                }

                MouseArea {
                    id: tileMouse

                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onClicked: {
                        root.current = 1;
                        root.sel = tile.index;
                        root.activate(1);
                    }
                }
            }
        }
    }
}
