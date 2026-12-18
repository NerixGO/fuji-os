import QtQuick
import QtQuick.Layouts

// Fuji Settings: one setting — icon, title, description on the left; its control on the right
Item {
    id: row

    default property alias control: slot.data
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property bool divider: true

    Layout.fillWidth: true
    implicitHeight: Math.max(52, texts.implicitHeight + 20, slot.implicitHeight + 16) // controls may wrap (chips)

    Rectangle {
        visible: row.divider
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 16; rightMargin: 16 }
        height: 1
        color: "#0cffffff"
    }
    RowLayout {
        anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
        spacing: 14
        Rectangle {
            visible: row.icon !== ""
            implicitWidth: 32; implicitHeight: 32; radius: 9
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
            Icon { anchors.centerIn: parent; text: row.icon; size: 18; color: Theme.accent }
        }
        ColumnLayout {
            id: texts
            Layout.fillWidth: true
            spacing: 2
            Label { text: row.title; font.pixelSize: 13; Layout.fillWidth: true; elide: Text.ElideRight }
            Label { visible: row.subtitle !== ""; text: row.subtitle; font.pixelSize: 11; color: Theme.subtext; Layout.fillWidth: true; wrapMode: Text.WordWrap }
        }
        RowLayout { id: slot; spacing: 8 }
    }
}
