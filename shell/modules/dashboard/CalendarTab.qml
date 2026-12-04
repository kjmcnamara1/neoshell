pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.config
import qs.theme
import "calendar.js" as C

// Month grid. Weeks start on the locale's first day (Qt.locale().firstDayOfWeek;
// Monday in most of Europe, Sunday in en_US). Week numbers are ISO 8601.
// Inner: h/l day, j/k week. Either level: H/L or [ ] month, t today, w week numbers.
DashTab {
    id: root

    readonly property int firstDow: Qt.locale().firstDayOfWeek
    readonly property var today: C.fromDate(clock.date)
    property var sel: C.fromDate(new Date())
    property bool weekNumbers: Config.get("dashboard.weekNumbers", false)
    readonly property var rows: C.grid(sel.y, sel.m, firstDow)
    readonly property real cellW: (width - (weekNumbers ? 44 : 0)) / 7
    readonly property real cellH: (height - header.height - dayNames.height - 20) / 6

    function key(action: string, inner: bool): void {
        if (action === "week_numbers") {
            weekNumbers = !weekNumbers;
            return;
        }
        // hjkl move the day only with inner focus; at tab level they switch tabs.
        if (!inner && ["left", "right", "up", "down"].indexOf(action) >= 0)
            return;
        const next = C.step(sel, action, today);
        if (next)
            sel = next;
    }

    hints: [
        {
            action: "prev_page",
            label: "month"
        },
        {
            action: "next_page",
            label: "month"
        },
        {
            action: "today",
            label: "today"
        },
        {
            action: "week_numbers",
            label: "weeks"
        }
    ]

    SystemClock {
        id: clock

        precision: SystemClock.Minutes
    }

    Row {
        id: header

        width: parent.width
        height: 40

        DashText {
            text: Qt.locale().standaloneMonthName(root.sel.m) + " " + root.sel.y
            size: 8
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Row {
        id: dayNames

        anchors.top: header.bottom
        anchors.topMargin: 10
        x: root.weekNumbers ? 44 : 0
        height: 24

        Repeater {
            model: C.columns(root.firstDow)

            DashText {
                required property int modelData

                width: root.cellW
                horizontalAlignment: Text.AlignHCenter
                // QML Locale.dayName: 0 = Sunday.
                text: Qt.locale().dayName(modelData, Locale.ShortFormat)
                color: modelData === 0 || modelData === 6 ? Theme.accent2 : Theme.muted
            }
        }
    }

    Column {
        anchors.top: dayNames.bottom
        anchors.topMargin: 10

        Repeater {
            model: root.rows

            Row {
                id: weekRow

                required property var modelData

                height: root.cellH

                DashText {
                    visible: root.weekNumbers
                    width: 44
                    height: parent.height
                    verticalAlignment: Text.AlignVCenter
                    text: "W" + weekRow.modelData.week
                    color: Theme.muted
                    size: -2
                }

                Repeater {
                    model: weekRow.modelData.days

                    Item {
                        id: cell

                        required property var modelData
                        readonly property bool isSel: C.same(modelData, root.sel)
                        readonly property bool isToday: C.same(modelData, root.today)

                        width: root.cellW
                        height: root.cellH

                        Rectangle {
                            anchors.centerIn: parent
                            width: Math.min(parent.width, parent.height) - 6
                            height: width
                            radius: width / 2
                            color: cell.isToday ? Qt.alpha(Theme.accent, 0.85) : cell.isSel ? Qt.alpha(Theme.accent, 0.2) : "transparent"
                            border.width: cell.isSel ? 2 : 0
                            border.color: root.inner ? Theme.accent : Qt.alpha(Theme.accent, 0.5)
                        }

                        DashText {
                            anchors.centerIn: parent
                            text: cell.modelData.d
                            size: 3
                            font.bold: cell.isToday
                            color: cell.isToday ? Theme.bg : cell.modelData.inMonth ? Theme.fg : Qt.alpha(Theme.muted, 0.6)
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.sel = {
                                y: cell.modelData.y,
                                m: cell.modelData.m,
                                d: cell.modelData.d
                            }
                        }
                    }
                }
            }
        }
    }
}
