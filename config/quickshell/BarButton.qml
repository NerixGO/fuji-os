import QtQuick
import QtQuick.Layouts

// Hoverable button (bar items and panel buttons); put Icon/Label children in it
Rectangle {
    id: button

    default property alias content: inner.data
    property bool active: false
    property color hoverColor: Theme.hover
    property bool enabled: true
    // Staggered "hop" when a group of buttons slides out (the bar's status icons): each one pops
    // up a little after the previous one
    property int revealIndex: -1
    property bool revealed: true

    signal clicked(var mouse)
    signal scrolled(var wheel)

    implicitWidth: inner.implicitWidth + 14
    implicitHeight: 24
    radius: 8
    opacity: enabled ? 1 : 0.35
    color: active ? Qt.alpha(Theme.accent, 0.18) : area.containsMouse && enabled ? hoverColor : "transparent"

    Behavior on color {
        ColorAnimation { duration: 120 }
    }

    RowLayout {
        id: inner
        anchors.centerIn: parent
        spacing: 5
        opacity: button.revealed ? 1 : 0
        transform: Translate {
            y: button.revealed ? 0 : 9
            Behavior on y {
                enabled: button.revealIndex >= 0
                SequentialAnimation {
                    PauseAnimation { duration: button.revealed ? button.revealIndex * 38 : 0 }
                    NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
                }
            }
        }
        Behavior on opacity {
            enabled: button.revealIndex >= 0
            SequentialAnimation {
                PauseAnimation { duration: button.revealed ? button.revealIndex * 38 : 0 }
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: button.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: mouse => {
            if (button.enabled)
                button.clicked(mouse);
        }
        // A quick second click arrives as a double click, not a click: treat it as another click
        onDoubleClicked: mouse => {
            if (button.enabled)
                button.clicked(mouse);
        }
        onWheel: wheel => button.scrolled(wheel)
    }
}
