import QtQuick
import qs.services
import qs.theme

// Current conditions: multi-colour icon + temperature; click opens the forecast.
BarWidget {
    id: root

    shown: Weather.ready

    popup: Component {
        WeatherPopup {}
    }

    WeatherIcon {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        visible: Weather.ready
        code: Weather.ready ? Weather.current.code : 0
        isDay: Weather.ready ? Weather.current.isDay : true
        size: Theme.fontSize + 4
    }

    BarText {
        text: Weather.ready ? Math.round(Weather.current.temp) + "°" : ""
    }
}
