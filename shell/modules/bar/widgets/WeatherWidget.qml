import QtQuick
import qs.services

// Current conditions from Weather (code → glyph via Weather.icon).
BarWidget {
    id: root

    onTriggered: ShellState.dashboardRequested("weather")

    shown: Weather.ready

    BarText {
        glyph: true
        text: Weather.ready ? Weather.icon(Weather.current.code, Weather.current.isDay) : ""
    }

    BarText {
        text: Weather.ready ? Math.round(Weather.current.temp) + (Weather.units === "imperial" ? "°F" : "°C") : ""
    }
}
