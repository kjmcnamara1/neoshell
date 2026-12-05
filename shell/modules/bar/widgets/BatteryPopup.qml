pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import qs.theme

// Battery details (percent, state, capacity, health, cycles, rate, time to
// full/empty) and the power-profile picker (h/l or Enter on a profile).
BarPopup {
    id: root

    readonly property var dev: UPower.displayDevice
    readonly property var bat: UPower.devices.values.find(d => d.isLaptopBattery) ?? dev // qmllint disable missing-property
    readonly property var profiles: [PowerProfile.PowerSaver, PowerProfile.Balanced].concat(PowerProfiles.hasPerformanceProfile ? [PowerProfile.Performance] : [])
    property int cycles: -1

    function dur(s: real): string {
        if (!(s > 0))
            return "—";
        const m = Math.round(s / 60);
        return (m >= 60 ? Math.floor(m / 60) + " h " : "") + m % 60 + " min";
    }

    function stateText(s: int): string {
        return s === UPowerDeviceState.Charging ? "Charging" : s === UPowerDeviceState.Discharging ? "On battery" : s === UPowerDeviceState.FullyCharged ? "Fully charged" : s === UPowerDeviceState.PendingCharge ? "Plugged in, not charging" : s === UPowerDeviceState.Empty ? "Empty" : "Unknown";
    }

    function activate(i: int): void {
        PowerProfiles.profile = profiles[i];
    }

    function adjust(i: int, delta: int): void {
        const cur = profiles.indexOf(PowerProfiles.profile);
        current = Math.max(0, Math.min(profiles.length - 1, cur + delta));
        PowerProfiles.profile = profiles[current];
    }

    width: 380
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

    FileView {
        path: root.bat && root.bat.nativePath ? "/sys/class/power_supply/" + root.bat.nativePath + "/cycle_count" : ""
        printErrors: false
        onLoaded: root.cycles = parseInt(text()) || -1
    }

    Card {
        width: root.width
        height: info.implicitHeight + 2 * padding

        Column {
            id: info

            width: parent.width
            spacing: 8

            Row {
                width: parent.width

                PopupText {
                    width: parent.width / 2
                    text: root.dev ? Math.round(root.dev.percentage * 100) + "%" : "—"
                    size: 14
                    font.bold: true
                }

                PopupText {
                    width: parent.width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    text: root.dev ? root.stateText(root.dev.state) : ""
                    color: Theme.muted
                }
            }

            Rectangle {
                width: parent.width
                height: 8
                radius: 4
                color: Qt.alpha(Theme.fg, 0.15)

                Rectangle {
                    width: parent.width * (root.dev ? root.dev.percentage : 0)
                    height: parent.height
                    radius: parent.radius
                    color: root.dev && root.dev.percentage <= 0.1 ? Theme.urgent : root.dev && root.dev.percentage <= 0.25 ? Theme.warn : Theme.accent
                }
            }

            Grid {
                columns: 2
                columnSpacing: 20
                rowSpacing: 3

                Repeater {
                    model: root.dev ? [["Capacity", root.dev.energyCapacity > 0 ? root.dev.energyCapacity.toFixed(1) + " Wh" : "—"], ["Energy", root.dev.energy.toFixed(1) + " Wh"], ["Health", root.bat && root.bat.healthSupported ? Math.round(root.bat.healthPercentage) + "%" : "—"], ["Cycles", root.cycles >= 0 ? String(root.cycles) : "—"], [root.dev.state === UPowerDeviceState.Charging ? "Charging at" : "Draining at", Math.abs(root.dev.changeRate) > 0 ? Math.abs(root.dev.changeRate).toFixed(1) + " W" : "—"], [root.dev.state === UPowerDeviceState.Charging ? "Full in" : "Time left", root.dur(root.dev.state === UPowerDeviceState.Charging ? root.dev.timeToFull : root.dev.timeToEmpty)]].reduce((a, kv) => a.concat(kv), []) : []

                    PopupText {
                        required property string modelData
                        required property int index

                        text: modelData
                        color: index % 2 === 0 ? Theme.muted : Theme.fg
                    }
                }
            }
        }
    }

    PopupText {
        text: "POWER PROFILE"
        size: -2
        color: Theme.muted
        topPadding: 6
    }

    Repeater {
        model: root.profiles

        PopupRow {
            required property int modelData
            required property int index

            glyph: String.fromCodePoint(modelData === PowerProfile.PowerSaver ? 0xF032A : modelData === PowerProfile.Performance ? 0xF04C5 : 0xF05D1)
            label: PowerProfile.toString(modelData)
            active: PowerProfiles.profile === modelData
            selected: root.current === index
            onClicked: root.activate(index)
        }
    }
}
