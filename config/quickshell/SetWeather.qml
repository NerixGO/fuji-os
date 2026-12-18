import QtQuick
import QtQuick.Layouts

// Fuji Settings → Weather
ColumnLayout {
    id: page
    spacing: 22

    SSection {
        title: "Weather"
        hint: "From Open-Meteo: free, no account"
        resetGroup: "weather"
        SSwitch {
            divider: false
            icon: "partly_cloudy_day"
            title: "Weather"
            subtitle: Settings.weather.enabled ? "Shown on the bar, in the calendar and on the lock screen" : "Off: no weather anywhere, nothing is downloaded"
            checked: Settings.weather.enabled
            onToggled: v => { Settings.weather.enabled = v; Settings.save(); }
        }
        SSwitch {
            visible: Settings.weather.enabled
            icon: "top_panel_open"
            title: "On the bar"
            subtitle: "Icon and temperature next to the clock"
            checked: Settings.bar.weather
            onToggled: v => { Settings.bar.weather = v; Settings.save(); }
        }
        SChoice {
            visible: Settings.weather.enabled
            icon: "thermostat"
            title: "Units"
            options: [{ value: "metric", label: "°C · km/h" }, { value: "imperial", label: "°F · mph" }]
            selected: Settings.weather.units
            onPicked: v => { Settings.weather.units = v; Settings.save(); }
        }
    }

    SSection {
        visible: Settings.weather.enabled
        title: "Location"
        SRow {
            divider: false
            icon: "location_on"
            title: Weather.location ? Weather.location.name : "Not set"
            subtitle: Weather.location ? [Weather.location.region, Weather.location.country].filter(s => s).join(", ") : "Search your city below"
        }
        SRow {
            icon: "search"
            title: "Change"
            STextBox {
                id: place
                implicitWidth: 240
                placeholder: "City or town…"
                onTextChanged: findLater.restart()
                Timer { id: findLater; interval: 300; onTriggered: Weather.search(place.text) }
            }
        }
        Repeater {
            model: place.text.trim().length >= 2 ? Weather.results : []
            delegate: SRow {
                required property var modelData
                icon: "pin_drop"
                title: modelData.name
                subtitle: [modelData.region, modelData.country].filter(s => s).join(", ")
                SButton {
                    text: "Use"
                    onClicked: {
                        Weather.setLocation(modelData);
                        place.text = "";
                    }
                }
            }
        }
    }
}
