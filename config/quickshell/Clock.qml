import QtQuick
import QtQuick.Layouts
import Quickshell

// Weather + date + time; click for the calendar (up next, your events and the forecast are inside it)
Pill {
    id: root

    required property var barWindow
    property bool compact: false

    SystemClock {
        id: clock
        precision: Settings.bar.seconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    BarButton {
        id: button
        active: ShellState.openPanel === "calendar"
        onClicked: ShellState.togglePanel("calendar")

        // Weather (part of the calendar: the forecast opens inside it)
        Icon {
            visible: Settings.bar.weather && Weather.enabled && Weather.current !== null
            text: Weather.current ? Weather.icon(Weather.current.code, Weather.current.isDay) : ""
            fill: true
            color: Weather.current ? Weather.color(Weather.current.code, Weather.current.isDay) : Theme.subtext
        }
        Label {
            visible: Settings.bar.weather && Weather.enabled && Weather.current !== null
            text: Weather.current ? Math.round(Weather.current.temp) + "°" : ""
        }
        Rectangle {
            visible: Settings.bar.weather && Weather.enabled && Weather.current !== null
            implicitWidth: 1
            implicitHeight: 14
            color: Theme.border
        }
        Label { visible: !root.compact && Settings.bar.date; text: Qt.formatDateTime(clock.date, "ddd d MMM"); color: Theme.subtext }
        Label {
            text: Qt.formatDateTime(clock.date, (Settings.bar.clock24 ? "HH:mm" : "h:mm") + (Settings.bar.seconds ? ":ss" : "") + (Settings.bar.clock24 ? "" : " AP"))
            font.weight: Font.DemiBold
        }

        Dropdown {
            name: "calendar"
            target: button
            barWindow: root.barWindow
            panelWidth: 800
            CalendarPanel { id: calendarPanel; active: ShellState.openPanel === "calendar" }
        }
    }
}
