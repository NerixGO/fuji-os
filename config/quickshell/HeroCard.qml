import QtQuick

// The main card of a bar panel (sound output, a monitor, the battery, the main connection):
// a soft theme gradient; `dim` = off / muted
Rectangle {
    property bool dim: false

    radius: 16
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Qt.alpha(Theme.accent, dim ? 0.06 : 0.16) }
        GradientStop { position: 1; color: Qt.alpha(Theme.accent2, dim ? 0.02 : 0.05) }
    }
    border.color: Qt.alpha(Theme.accent, dim ? 0.15 : 0.32)
    border.width: 1
}
