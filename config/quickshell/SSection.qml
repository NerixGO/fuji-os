import QtQuick
import QtQuick.Layouts

// Fuji Settings: card with a title (and a "Reset to default" link when something in it changed)
ColumnLayout {
    id: sec

    default property alias content: body.data
    property string title: ""
    property string hint: ""
    // Reset: the Settings group and keys this card controls (keys empty = the whole group)
    property string resetGroup: ""
    property var resetKeys: []
    readonly property var keys: resetKeys.length ? resetKeys : null
    readonly property bool changed: resetGroup !== "" && !Settings.isDefault(resetGroup, keys)

    Layout.fillWidth: true
    spacing: 8

    RowLayout {
        visible: sec.title !== "" || sec.resetGroup !== ""
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        spacing: 8
        Label { text: sec.title; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text }
        Label { text: sec.hint; font.pixelSize: 11; color: Theme.subtext; Layout.fillWidth: true; elide: Text.ElideRight }
        Rectangle {
            visible: sec.changed
            implicitWidth: resetRow.implicitWidth + 16
            implicitHeight: 24
            radius: 7
            color: resetMouse.containsMouse ? Theme.hover : "transparent"
            RowLayout {
                id: resetRow
                anchors.centerIn: parent
                spacing: 4
                Icon { text: "restart_alt"; size: 14; color: Theme.subtext }
                Label { text: "Reset to default"; font.pixelSize: 11; color: Theme.subtext }
            }
            MouseArea { id: resetMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Settings.reset(sec.resetGroup, sec.keys) }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: body.implicitHeight + 8
        radius: 14
        color: Theme.surface2
        border.width: 1
        border.color: Theme.border
        ColumnLayout {
            id: body
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 4 }
            spacing: 0
        }
    }
}
