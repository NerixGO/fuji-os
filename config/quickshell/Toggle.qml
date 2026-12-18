import QtQuick

// On/off switch
Rectangle {
    id: toggle

    property bool checked: false

    signal toggled

    implicitWidth: 36
    implicitHeight: 20
    radius: 10
    color: checked ? Theme.accent : Theme.dim

    Behavior on color {
        ColorAnimation { duration: 150 }
    }

    Rectangle {
        x: toggle.checked ? toggle.width - width - 3 : 3
        anchors.verticalCenter: parent.verticalCenter
        width: 14
        height: 14
        radius: 7
        color: toggle.checked ? Theme.accentText : Theme.text

        Behavior on x {
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: toggle.toggled()
        onDoubleClicked: toggle.toggled() // quick second click
    }
}
