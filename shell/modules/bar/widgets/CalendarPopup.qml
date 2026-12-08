pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.config
import qs.theme
import "calendar.js" as C

// Month grid. Weeks start on the locale's first day (Qt.locale().firstDayOfWeek;
// Monday in most of Europe, Sunday in en_US). Week numbers are ISO 8601.
// hjkl day/week, H/L or [ ] month (also the header arrows), J/K year, t today,
// w week numbers.
BarPopup {
    id: root

    readonly property int firstDow: Qt.locale().firstDayOfWeek
    readonly property var today: C.fromDate(clock.date)
    property var sel: C.fromDate(new Date())
    property bool weekNumbers: Config.get("bar.calendarWeekNumbers", false)
    readonly property bool holidays: Config.get("bar.calendarHolidays", true)
    readonly property bool feasts: Config.get("bar.calendarFeasts", true)
    readonly property var selEvents: C.events(sel, holidays, feasts)

    function eventColor(kind: string): color {
        return kind === "us" ? Theme.urgent : Theme.accent2;
    }
    readonly property var rows: C.grid(sel.y, sel.m, firstDow)
    readonly property real weekW: Theme.s(52)
    readonly property real cellW: Theme.s(68)
    readonly property real cellH: Theme.s(58)

    function key(name: string, count: int): bool {
        if (name === "week_numbers") {
            weekNumbers = !weekNumbers;
            return true;
        }
        let next = null;
        for (let i = 0; i < count; i++)
            next = C.step(next ?? sel, name, today);
        if (next)
            sel = next;
        return next !== null;
    }

    width: (weekNumbers ? weekW + 9 : 0) + 7 * cellW
    spacing: 8
    hints: [
        {
            action: "prev_page",
            label: "month"
        },
        {
            action: "next_year",
            label: "year+"
        },
        {
            action: "prev_year",
            label: "year-"
        },
        {
            action: "today",
            label: "today"
        },
        {
            action: "week_numbers",
            label: "weeks"
        },
        {
            action: "close",
            label: "close"
        }
    ]

    SystemClock {
        id: clock

        precision: SystemClock.Minutes
    }

    Item {
        width: parent.width
        height: Theme.s(64)

        PopupText {
            id: prevArrow

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "\u{F0141}"
            size: 14
            color: prevMouse.containsMouse ? Theme.primary : Theme.muted

            MouseArea {
                id: prevMouse

                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.key("prev_page", 1)
            }
        }

        PopupText {
            anchors.centerIn: parent
            text: root.sel.y + " " + Qt.locale().standaloneMonthName(root.sel.m) + " " + root.sel.d
            size: 14
            font.bold: true
        }

        PopupText {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "\u{F0142}"
            size: 14
            color: nextMouse.containsMouse ? Theme.primary : Theme.muted

            MouseArea {
                id: nextMouse

                anchors.fill: parent
                anchors.margins: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.key("next_page", 1)
            }
        }
    }

    Row {
        x: root.weekNumbers ? root.weekW + 9 : 0
        height: Theme.s(32)

        Repeater {
            model: C.columns(root.firstDow)

            PopupText {
                required property int modelData

                width: root.cellW
                horizontalAlignment: Text.AlignHCenter
                // QML Locale.dayName: 0 = Sunday.
                text: Qt.locale().dayName(modelData, Locale.ShortFormat).toUpperCase()
                font.bold: true
                size: 1
                color: modelData === 0 || modelData === 6 ? Theme.info : Theme.muted
            }
        }
    }

    Row {
        spacing: 0

        Column {
            visible: root.weekNumbers

            Repeater {
                model: root.rows

                PopupText {
                    required property var modelData

                    width: root.weekW
                    height: root.cellH
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: modelData.week
                    color: Theme.muted
                    size: 1
                }
            }
        }

        // Divider between week numbers and days.
        Item {
            visible: root.weekNumbers
            width: 9
            height: root.cellH * root.rows.length

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 1
                height: parent.height - 8
                y: 4
                color: Qt.alpha(Theme.muted, 0.4)
            }
        }

        Column {
            Repeater {
                model: root.rows

                Row {
                    id: weekRow

                    required property var modelData

                    height: root.cellH

                    Repeater {
                        model: weekRow.modelData.days

                        Item {
                            id: cell

                            required property var modelData
                            readonly property bool isSel: C.same(modelData, root.sel)
                            readonly property bool isToday: C.same(modelData, root.today)
                            readonly property var events: C.events(modelData, root.holidays, root.feasts)

                            width: root.cellW
                            height: root.cellH

                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.min(parent.width, parent.height) - Theme.s(6)
                                height: width
                                radius: width / 2
                                color: cell.isToday ? Qt.alpha(Theme.accent, 0.85) : cell.isSel ? Qt.alpha(Theme.primary, 0.2) : cellMouse.containsMouse ? Qt.alpha(Theme.fg, 0.08) : "transparent"
                                border.width: cell.isSel ? 2 : 0
                                border.color: Theme.primary
                            }

                            PopupText {
                                anchors.centerIn: parent
                                text: cell.modelData.d
                                size: 6
                                font.bold: cell.isToday
                                color: cell.isToday ? Theme.bg : cell.modelData.inMonth ? Theme.fg : Qt.alpha(Theme.muted, 0.6)
                            }

                            // One dot per holiday/feast under the number (red US, yellow Catholic).
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: parent.height / 2 + Theme.s(13)
                                spacing: Theme.s(3)

                                Repeater {
                                    model: cell.events

                                    Rectangle {
                                        required property var modelData

                                        width: Theme.s(5)
                                        height: width
                                        radius: width / 2
                                        color: Qt.alpha(root.eventColor(modelData.kind), cell.modelData.inMonth ? 1 : 0.5)
                                        border.width: cell.isToday ? 1 : 0
                                        border.color: Theme.bg
                                    }
                                }
                            }

                            MouseArea {
                                id: cellMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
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

    // Selected day's holidays/feasts (empty line otherwise, so the popup keeps its size).
    Item {
        visible: root.holidays || root.feasts
        width: parent.width
        height: Theme.s(28)

        Row {
            anchors.centerIn: parent
            spacing: Theme.s(16)

            Repeater {
                model: root.selEvents

                PopupText {
                    required property var modelData

                    text: modelData.name
                    size: 2
                    color: root.eventColor(modelData.kind)
                }
            }
        }
    }
}
