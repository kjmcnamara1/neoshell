import QtQuick
import Quickshell
import qs.config

// Date/time in `[bar] clock` (Qt date format).
BarWidget {
    id: root

    readonly property string format: Config.get("bar.clock", "ddd MMM d  HH:mm")

    SystemClock {
        id: clock

        precision: /s/.test(root.format) ? SystemClock.Seconds : SystemClock.Minutes
    }

    BarText {
        text: Qt.formatDateTime(clock.date, root.format)
    }
}
