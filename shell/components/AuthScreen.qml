pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.theme
import "authnav.js" as AN

// Full-screen layout shared by lockscreen and greeter (spec §4, §8.10, §8.11):
// blurred wallpaper, big clock + date, the AuthCard (`card`, placed by the
// caller; only on the focused screen) and a bottom row with keyboard layout,
// battery and the power actions, and the on-screen keyboard while the card
// asks for it. Drawing only: the surface owns keys and nav; pills report
// powerHovered(i) / powerClicked(i) (first click arms, second runs).
Item {
    id: root

    property string wallpaper: ""
    // The AuthCard (or nothing on secondary screens), centred under the clock.
    property AuthCard card: null
    property string layout: ""
    property string battery: ""
    property var powerActions: ["suspend", "reboot", "poweroff"]
    property int powerIndex: 0
    property bool powerSelected: false
    property string confirm: ""
    // Left of the bottom row, e.g. "mock" in mock modes.
    property string note: ""

    signal powerHovered(int index)
    signal powerClicked(int index)

    BlurredWallpaper {
        anchors.fill: parent
        source: root.wallpaper
        dim: Qt.rgba(0, 0, 0, 0.3)
    }

    // Fallback when there is no wallpaper: the theme background.
    Rectangle {
        anchors.fill: parent
        z: -1
        color: Theme.bg
    }

    SystemClock {
        id: clock

        precision: SystemClock.Minutes
    }

    Column {
        id: clockCol

        anchors.horizontalCenter: parent.horizontalCenter
        y: root.card ? Math.max(40, root.height * 0.5 - root.card.height * 0.5 - height - 36) : root.height * 0.5 - height * 0.5
        spacing: 2

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: Theme.fg
            font.family: Theme.fontFamily
            font.pixelSize: Math.min(140, root.height * 0.12)
            font.bold: true
            style: Text.Raised
            styleColor: Qt.rgba(0, 0, 0, 0.25)
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "dddd, d MMMM")
            color: Qt.alpha(Theme.fg, 0.85)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize + 7
        }
    }

    Item {
        id: cardSlot

        anchors.horizontalCenter: parent.horizontalCenter
        y: clockCol.y + clockCol.height + 36
        width: root.card ? root.card.width : 0
        height: root.card ? root.card.height : 0
        Component.onCompleted: root.placeCard()
    }

    onCardChanged: placeCard()

    function placeCard(): void {
        if (card) {
            card.parent = cardSlot;
            card.oskAvailable = true;
        }
    }

    // SystemClock uses QTimer (CLOCK_MONOTONIC), which pauses during suspend;
    // callers invoke this on wake so surviving screens don't keep pre-sleep time.
    function syncClock(): void {
        clock.enabled = false;
        clock.enabled = true;
    }

    GlassPanel {
        id: bottomBar

        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 48, bottomRow.implicitWidth + 32)
        height: bottomRow.implicitHeight + 16
        radius: height / 2

        Row {
            id: bottomRow

            anchors.centerIn: parent
            spacing: 18

            Text {
                visible: root.note !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.note
                color: Theme.warn
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 1
                font.bold: true
            }

            Text {
                visible: root.layout !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: "⌨  " + root.layout
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 1
            }

            Text {
                visible: root.battery !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.battery
                color: Theme.fg
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize - 1
            }

            Rectangle {
                visible: root.layout !== "" || root.battery !== "" || root.note !== ""
                width: 1
                height: 18
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.alpha(Theme.fg, 0.2)
            }

            Repeater {
                model: root.powerActions

                Rectangle {
                    id: pill

                    required property string modelData
                    required property int index
                    readonly property bool current: (root.powerSelected && root.powerIndex === index) || pillMouse.containsMouse
                    readonly property bool confirming: root.confirm === modelData

                    width: pillText.implicitWidth + 22
                    height: pillText.implicitHeight + 10
                    radius: height / 2
                    color: confirming ? Qt.alpha(Theme.urgent, 0.35) : current ? Qt.alpha(Theme.primary, 0.25) : "transparent"
                    border.width: current || confirming ? 1 : 0
                    border.color: confirming ? Theme.urgent : Theme.primary

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.dur(120)
                        }
                    }

                    MouseArea {
                        id: pillMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.powerHovered(pill.index)
                        onClicked: root.powerClicked(pill.index)
                    }

                    Text {
                        id: pillText

                        anchors.centerIn: parent
                        text: pill.confirming ? "Again: " + AN.powerLabel(pill.modelData).toLowerCase() + "?" : AN.powerLabel(pill.modelData)
                        color: pill.current || pill.confirming ? Theme.fg : Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize - 1
                        font.bold: pill.current
                    }
                }
            }
        }
    }

    OnScreenKeyboard {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: bottomBar.top
        anchors.bottomMargin: 16
        width: Math.min(root.width - 48, 720)
        visible: root.card !== null && root.card.oskOpen
        target: root.card ? root.card.oskTarget : null
        onEntered: root.card.oskEnter()
        onCloseRequested: root.card.oskOpen = false
    }
}
