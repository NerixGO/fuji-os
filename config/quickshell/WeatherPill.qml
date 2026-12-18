import QtQuick
import QtQuick.Layouts

// Weather icon + temperature; click for the forecast (and to choose the location)
Pill {
    id: root

    visible: Settings.bar.weather

    required property var barWindow

    BarButton {
        id: button
        active: ShellState.openPanel === "weather"
        onClicked: ShellState.togglePanel("weather")

        Icon {
            text: Weather.current ? Weather.icon(Weather.current.code, Weather.current.isDay) : "partly_cloudy_day"
            fill: true
            color: Weather.current ? Weather.color(Weather.current.code, Weather.current.isDay) : Theme.subtext
        }
        Label {
            text: Weather.current ? Math.round(Weather.current.temp) + "°" : Weather.location ? "…" : "Weather"
            color: Weather.current ? Theme.text : Theme.subtext
        }

        Dropdown {
            name: "weather"
            target: button
            barWindow: root.barWindow
            panelWidth: 340
            WeatherPanel { active: ShellState.openPanel === "weather" }
        }
    }
}
