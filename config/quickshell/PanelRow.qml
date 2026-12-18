import QtQuick
import QtQuick.Layouts

// Clickable list row: icon, title, subtitle, optional controls on the right
Rectangle {
    id: row

    property string icon
    property string title
    property string subtitle
    property bool active: false
    default property alias trailing: trail.data

    signal clicked

    Layout.fillWidth: true
    implicitHeight: subtitle !== "" ? 46 : 38
    radius: 12
    color: active ? Qt.alpha(Theme.accent, 0.14) : area.containsMouse ? Theme.hover : Qt.rgba(1, 1, 1, 0.03)

    // Accent bar on the active row
    Rectangle {
        visible: row.active
        anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 3 }
        width: 3
        height: parent.height - 16
        radius: 1.5
        color: Theme.accent
    }

    Behavior on color {
        ColorAnimation { duration: 100 }
    }

    // Below the content so buttons in `trailing` get their own clicks
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.clicked()
        onDoubleClicked: row.clicked() // quick second click
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 8
        spacing: 10

        Icon {
            visible: row.icon !== ""
            text: row.icon
            size: 18
            fill: row.active
            color: row.active ? Theme.accent : Theme.text
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: row.title
                color: row.active ? Theme.accent : Theme.text
            }
            Label {
                Layout.fillWidth: true
                visible: row.subtitle !== ""
                elide: Text.ElideRight
                text: row.subtitle
                font.pixelSize: 10
                font.weight: Font.Normal
                color: Theme.subtext
            }
        }

        RowLayout {
            id: trail
            spacing: 4
        }
    }
}
