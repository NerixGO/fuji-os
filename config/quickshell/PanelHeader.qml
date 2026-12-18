import QtQuick
import QtQuick.Layouts

// Panel title row: icon (in a tinted tile), title, and optional controls on the right
RowLayout {
    id: header
    property string icon
    property string title
    default property alias trailing: trail.data

    Layout.fillWidth: true
    Layout.bottomMargin: 4
    spacing: 10

    Rectangle {
        implicitWidth: 32
        implicitHeight: 32
        radius: 11
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.28) }
            GradientStop { position: 1; color: Qt.alpha(Theme.accent2, 0.16) }
        }
        Icon { anchors.centerIn: parent; text: header.icon; size: 18; color: Theme.accent; fill: true }
    }

    Label {
        Layout.fillWidth: true
        text: header.title
        font.pixelSize: 15
        font.weight: Font.Bold
    }

    RowLayout {
        id: trail
        spacing: 6
    }
}
