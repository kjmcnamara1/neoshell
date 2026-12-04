// The Weather service lands with the location/weather branch; until then the
// linter cannot see it. Not in the default [bar] lists until that merge.
// qmllint disable unqualified unused-imports
import QtQuick
import qs.services

// Current conditions from Weather (code → glyph via Weather.icon).
BarWidget {
    id: root

    shown: Weather.ready

    BarText {
        glyph: true
        text: Weather.ready ? Weather.icon(Weather.current.code, Weather.current.isDay) : ""
    }

    BarText {
        text: Weather.ready ? Math.round(Weather.current.temp) + (Weather.units === "imperial" ? "°F" : "°C") : ""
    }
}
