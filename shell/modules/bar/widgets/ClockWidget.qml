import QtQuick
import Quickshell
import qs.config
import qs.services
import "../../../services/weather.js" as W

// Date/time in `[bar] clock` (Qt date format); click opens the calendar.
// With a place picked for weather (Location `picked`) and [bar]
// clockFollowsLocation, it shows that place's local time and its name on hover.
BarWidget {
    id: root

    readonly property string format: Config.get("bar.clock", "ddd d • HH:mm")
    readonly property bool remote: Config.get("bar.clockFollowsLocation", true) && Location.source === "picked" && Weather.utcOffset !== null
    readonly property date when: remote ? W.atOffset(clock.date, Weather.utcOffset) : clock.date

    popup: Component {
        CalendarPopup {}
    }

    SystemClock {
        id: clock

        precision: /s/.test(root.format) ? SystemClock.Seconds : SystemClock.Minutes
    }

    Connections {
        target: Logind

        function onWoke(): void {
            clock.enabled = false;
            clock.enabled = true;
        }
    }

    BarText {
        text: Qt.formatDateTime(root.when, root.format)
        font.bold: true
    }

    BarText {
        visible: root.remote && root.hovered
        text: Location.city
        color: root.tint
    }
}
