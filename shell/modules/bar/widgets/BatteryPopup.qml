pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import qs.config
import qs.theme
import "battery.js" as B

// Battery: charge, state, capacity/health, remaining time and rate, the last
// 24 hours (hourly, from UPower's own history) and the power-profile picker
// (h/l or Enter on a profile).
BarPopup {
    id: root

    readonly property var dev: UPower.displayDevice
    readonly property var bat: UPower.devices.values.find(d => d.isLaptopBattery) ?? dev // qmllint disable missing-property
    readonly property var profiles: [PowerProfile.PowerSaver, PowerProfile.Balanced].concat(PowerProfiles.hasPerformanceProfile ? [PowerProfile.Performance] : [])
    readonly property real pct: dev ? dev.percentage * 100 : 0
    readonly property bool charging: dev !== null && dev.state === UPowerDeviceState.Charging
    readonly property bool pluggedIn: dev !== null && (charging || dev.state === UPowerDeviceState.PendingCharge || dev.state === UPowerDeviceState.FullyCharged)
    readonly property color levelColor: pluggedIn ? Theme.primary : pct <= Config.get("bar.batteryUrgent", 10) ? Theme.urgent : pct <= Config.get("bar.batteryWarn", 25) ? Theme.warn : Theme.fg
    readonly property string historyPath: bat && bat.nativePath ? "/org/freedesktop/UPower/devices/battery_" + bat.nativePath.replace(/[^A-Za-z0-9]/g, "_") : ""
    property var history: []

    function stateText(s: int): string {
        return s === UPowerDeviceState.Charging ? "Charging" : s === UPowerDeviceState.Discharging ? "Draining" : s === UPowerDeviceState.FullyCharged ? "Full" : s === UPowerDeviceState.PendingCharge ? "Plugged in, not charging" : s === UPowerDeviceState.Empty ? "Empty" : "Unknown";
    }

    function activate(i: int): void {
        PowerProfiles.profile = profiles[i];
    }

    function adjust(i: int, delta: int): void {
        const cur = profiles.indexOf(PowerProfiles.profile);
        current = Math.max(0, Math.min(profiles.length - 1, cur + delta));
        PowerProfiles.profile = profiles[current];
    }

    width: Theme.s(340)
    count: profiles.length
    current: Math.max(0, profiles.indexOf(PowerProfiles.profile))
    hints: [
        {
            action: "left",
            label: "profile"
        },
        {
            action: "close",
            label: "close"
        }
    ]

    Process {
        command: ["gdbus", "call", "--system", "--dest", "org.freedesktop.UPower", "--object-path", root.historyPath, "--method", "org.freedesktop.UPower.Device.GetHistory", "charge", "86400", "300"]
        running: root.historyPath !== ""

        stdout: StdioCollector {
            onStreamFinished: root.history = B.hourly(B.parseHistory(text), Math.floor(Date.now() / 1000), 24)
        }
    }

    PopupHeader {
        glyph: B.glyph(root.pct, root.charging)
        glyphColor: root.levelColor
        title: "Battery"
        status: root.dev ? root.stateText(root.dev.state) : ""
        rightText: root.dev ? Math.round(root.pct) + "%" : "—"
        rightColor: root.levelColor
        rightSize: Theme.fontSize // twice the base text height

        Rectangle {
            width: parent.width
            height: Theme.s(8)
            radius: height / 2
            color: Qt.alpha(Theme.fg, 0.15)

            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, root.pct / 100))
                height: parent.height
                radius: parent.radius
                color: root.levelColor
            }
        }

        Grid {
            width: parent.width
            columns: 2
            columnSpacing: Theme.s(16)
            rowSpacing: Theme.s(4)

            Repeater {
                model: root.dev ? [["Capacity", root.dev.energyCapacity > 0 ? root.dev.energyCapacity.toFixed(1) + " Wh" : "—"], [root.charging ? "Until full" : "Remaining", root.dev.state === UPowerDeviceState.FullyCharged ? "—" : B.duration(root.charging ? root.dev.timeToFull : root.dev.timeToEmpty)], ["Health", root.bat && root.bat.healthSupported ? Math.round(root.bat.healthPercentage) + "%" : "—"], ["Rate", B.rate(root.dev.changeRate, root.charging)]] : []

                Item {
                    required property var modelData
                    required property int index

                    width: (parent.width - Theme.s(16)) / 2
                    height: label.implicitHeight

                    PopupText {
                        id: label

                        text: parent.modelData[0]
                        color: Theme.muted
                    }

                    PopupText {
                        anchors.right: parent.right
                        text: parent.modelData[1]
                    }
                }
            }
        }
    }

    PopupSection {
        first: true
        text: "HISTORY"
    }

    Column {
        width: root.width
        spacing: Theme.s(4)

        BatteryChart {
            width: parent.width
            height: Theme.s(48)
            values: root.history.map(b => b ? b.pct : null)
            charging: root.history.map(b => b !== null && b.state === 1)
            color: Theme.fg
            chargeColor: Theme.primary
        }

        Item {
            width: parent.width
            height: ago.implicitHeight

            PopupText {
                id: ago

                text: "24 h ago"
                color: Theme.muted
                size: -3
            }

            PopupText {
                anchors.right: parent.right
                text: "now"
                color: Theme.muted
                size: -3
            }
        }
    }

    PopupRule {}

    Row {
        id: profileRow

        width: root.width
        spacing: Theme.s(8)

        Repeater {
            model: root.profiles

            Rectangle {
                id: tile

                required property int modelData
                required property int index
                readonly property bool active: PowerProfiles.profile === modelData
                readonly property bool selected: root.current === index

                width: (profileRow.width - profileRow.spacing * (root.profiles.length - 1)) / root.profiles.length
                height: Theme.s(64)
                radius: Theme.radius - 4
                color: Qt.alpha(active ? Theme.primary : Theme.overlay, active ? 0.25 : tileMouse.containsMouse ? 0.4 : 0.25)
                border.width: 1
                border.color: selected ? Theme.primary : Qt.alpha(Theme.fg, Theme.glassBorder)

                Column {
                    anchors.centerIn: parent
                    spacing: 2

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: String.fromCodePoint(tile.modelData === PowerProfile.PowerSaver ? 0xF032A : tile.modelData === PowerProfile.Performance ? 0xF04C5 : 0xF05D1)
                        color: tile.active ? Theme.primary : Theme.fg
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize + 9
                    }

                    PopupText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tile.modelData === PowerProfile.PowerSaver ? "Power Saver" : PowerProfile.toString(tile.modelData)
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
                        root.current = tile.index;
                        root.activate(tile.index);
                    }
                }
            }
        }
    }
}
