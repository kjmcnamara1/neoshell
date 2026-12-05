import QtQuick
import qs.services

// Current conditions: coloured glyph + temperature; click opens the forecast.
BarWidget {
    id: root

    shown: Weather.ready

    popup: Component {
        WeatherPopup {}
    }

    BarText {
        glyph: true
        text: Weather.ready ? Weather.icon(Weather.current.code, Weather.current.isDay) : ""
        color: Weather.ready ? Weather.color(Weather.current.code, Weather.current.isDay) : root.tint
    }

    BarText {
        text: Weather.ready ? Math.round(Weather.current.temp) + "°" : ""
    }
}
