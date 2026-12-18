import QtQuick
import QtQuick.Layouts
import Quickshell

// Dictation mic and capture camera.
// Mic: click = start / stop dictating, right click = settings.
// Camera: click = capture panel (or stop, while recording), right click = quick area screenshot.
Pill {
    id: root

    required property var barWindow

    BarButton {
        id: micButton
        active: ShellState.openPanel === "dictation"
        color: Dictation.phase === "listening" ? Qt.alpha(Theme.red, 0.2) : active ? Qt.alpha(Theme.accent, 0.18) : "transparent"
        onClicked: mouse => mouse.button === Qt.RightButton ? ShellState.togglePanel("dictation") : Dictation.toggle()

        Icon {
            text: Dictation.phase === "transcribing" ? "graphic_eq" : "mic"
            fill: Dictation.phase === "listening"
            color: Dictation.phase === "listening" ? Theme.red : Dictation.phase === "transcribing" ? Theme.accent : Theme.text
        }

        Dropdown {
            name: "dictation"
            target: micButton
            barWindow: root.barWindow
            panelWidth: 330
            DictationPanel { active: ShellState.openPanel === "dictation" }
        }
    }

    BarButton {
        id: captureButton
        active: ShellState.openPanel === "capture"
        color: Capture.recording ? Qt.alpha(Theme.red, 0.2) : active ? Qt.alpha(Theme.accent, 0.18) : "transparent"
        onClicked: mouse => {
            if (Capture.recording)
                Capture.toggleRecording();
            else if (mouse.button === Qt.RightButton)
                Capture.shot("area");
            else
                ShellState.togglePanel("capture");
        }

        Rectangle {
            visible: Capture.recording
            implicitWidth: 8
            implicitHeight: 8
            radius: 4
            color: Theme.red
            SequentialAnimation on opacity {
                running: Capture.recording
                loops: Animation.Infinite
                NumberAnimation { to: 0.3; duration: 700 }
                NumberAnimation { to: 1; duration: 700 }
            }
        }
        Label {
            visible: Capture.recording
            text: Math.floor(Capture.recSeconds / 60) + ":" + String(Capture.recSeconds % 60).padStart(2, "0")
            color: Theme.red
            font.weight: Font.DemiBold
        }
        // Saving (after stop): spinner until the file is written
        Icon {
            visible: Capture.saving
            text: "progress_activity"
            color: Theme.accent
            RotationAnimation on rotation {
                running: Capture.saving
                from: 0
                to: 360
                duration: 900
                loops: Animation.Infinite
            }
        }
        Icon {
            visible: !Capture.recording && !Capture.saving
            text: "photo_camera"
        }

        Dropdown {
            name: "capture"
            target: captureButton
            barWindow: root.barWindow
            panelWidth: 340
            CapturePanel { active: ShellState.openPanel === "capture" }
        }
    }
}
