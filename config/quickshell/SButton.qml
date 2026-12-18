import QtQuick
import QtQuick.Layouts

// Fuji Settings: button (primary = accent gradient; danger = red)
Rectangle {
    id: btn
    property string text: ""
    property string icon: ""
    property bool primary: false
    property bool danger: false
    signal clicked
    implicitWidth: btnRow.implicitWidth + 26
    implicitHeight: 32
    radius: 9
    gradient: primary ? grad : null
    color: primary ? "transparent" : danger ? (btnMouse.containsMouse ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.25) : Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.12))
        : btnMouse.containsMouse ? Theme.hover : "#0affffff"
    border.width: primary ? 0 : 1
    border.color: danger ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.4) : Theme.border
    scale: btnMouse.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: 90 } }
    Gradient {
        id: grad
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Theme.accent }
        GradientStop { position: 1; color: Theme.accent2 }
    }
    RowLayout {
        id: btnRow
        anchors.centerIn: parent
        spacing: 6
        Icon { visible: btn.icon !== ""; text: btn.icon; size: 16; color: btn.primary ? Theme.accentText : btn.danger ? Theme.red : Theme.text }
        Label { visible: btn.text !== ""; text: btn.text; font.pixelSize: 12; font.weight: btn.primary ? Font.DemiBold : Font.Medium; color: btn.primary ? Theme.accentText : btn.danger ? Theme.red : Theme.text }
    }
    MouseArea { id: btnMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: btn.clicked() }
}
