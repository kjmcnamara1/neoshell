import QtQuick
import Quickshell
import qs.config

// Date/time in `[bar] clock` (Qt date format); click opens the calendar.
BarWidget {
    id: root

    readonly property string format: Config.get("bar.clock", "ddd d • HH:mm")

    popup: Component {
        CalendarPopup {}
    }

    SystemClock {
        id: clock

        precision: /s/.test(root.format) ? SystemClock.Seconds : SystemClock.Minutes
    }

    BarText {
        text: Qt.formatDateTime(clock.date, root.format)
        font.bold: true
    }
}
