import QtQuick
import QtQuick.Layouts

// 0..1 slider; emits moved(value) on drag, click and scroll
Item {
    id: slider

    property real value: 0
    property bool muted: false
    property bool wheelEnabled: true // off inside scrolling lists: the wheel scrolls the list instead

    signal moved(real value)

    function set(v) {
        slider.moved(Math.max(0, Math.min(1, v)));
    }

    Layout.fillWidth: true
    implicitWidth: 200
    implicitHeight: 20

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 6
        radius: 3
        color: Theme.dim

        Rectangle {
            width: Math.max(height, track.width * Math.min(1, slider.value))
            height: parent.height
            radius: 3
            opacity: slider.muted ? 0.35 : 1

            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Theme.accent }
                GradientStop { position: 1; color: Theme.accent2 }
            }
        }
    }

    Rectangle {
        x: (slider.width - width) * Math.min(1, slider.value)
        anchors.verticalCenter: parent.verticalCenter
        width: area.pressed || area.containsMouse ? 16 : 14
        height: width
        radius: width / 2
        color: "#ffffff"

        Behavior on width {
            NumberAnimation { duration: 100 }
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => slider.set(mouse.x / width)
        onPositionChanged: mouse => {
            if (pressed)
                slider.set(mouse.x / width);
        }
        onWheel: wheel => {
            if (!slider.wheelEnabled) {
                wheel.accepted = false; // let the list scroll
                return;
            }
            slider.set(slider.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05));
        }
    }
}
