import QtQuick
import QtQuick.Layouts

// Fuji Settings: selectable chip
Rectangle {
    id: chip
    property string text: ""
    property bool active: false
    property string icon: ""
    property string font: ""
    signal clicked
    implicitWidth: chipRow.implicitWidth + 22
    implicitHeight: 30
    radius: 9
    color: active ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18) : chipMouse.containsMouse ? Theme.hover : "#0affffff"
    border.width: 1
    border.color: active ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55) : Theme.border
    Behavior on color { ColorAnimation { duration: 120 } }
    RowLayout {
        id: chipRow
        anchors.centerIn: parent
        spacing: 6
        Icon { visible: chip.icon !== ""; text: chip.icon; size: 15; color: chip.active ? Theme.accent : Theme.subtext }
        Label { text: chip.text; font.pixelSize: 12; font.family: chip.font || Theme.font; color: chip.active ? Theme.accent : Theme.text }
    }
    MouseArea { id: chipMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: chip.clicked() }
}
