import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Pipewire

// Floating pill at the bottom of the screen while dictating: live mic level, time, stop / cancel;
// then "Transcribing…" and "Typed ✓"
PanelWindow {
    id: window

    visible: Dictation.phase !== "idle"
    screen: {
        const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        for (let i = 0; i < Quickshell.screens.length; i++)
            if (Quickshell.screens[i].name === name)
                return Quickshell.screens[i];
        return null;
    }
    anchors.bottom: true
    margins.bottom: 36
    implicitWidth: pill.width
    implicitHeight: pill.height
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "dictation"

    readonly property var mic: Pipewire.defaultAudioSource

    PwObjectTracker {
        objects: [window.mic]
    }

    PwNodePeakMonitor {
        id: level
        node: window.mic
        enabled: Dictation.phase === "listening"
    }

    Rectangle {
        id: pill

        width: row.implicitWidth + 28
        height: 48
        radius: 24
        color: Theme.surface
        border.color: Dictation.phase === "listening" ? Qt.alpha(Theme.red, 0.5) : Dictation.phase === "error" ? Qt.alpha(Theme.red, 0.5) : Theme.border
        border.width: 1

        Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 12

            // Listening: pulsing dot + live level bars
            Rectangle {
                visible: Dictation.phase === "listening"
                implicitWidth: 10
                implicitHeight: 10
                radius: 5
                color: Theme.red
                SequentialAnimation on opacity {
                    running: Dictation.phase === "listening"
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.3; duration: 600 }
                    NumberAnimation { to: 1; duration: 600 }
                }
            }

            Row {
                visible: Dictation.phase === "listening"
                spacing: 3
                Repeater {
                    model: 7
                    delegate: Rectangle {
                        required property int index
                        // Middle bars react most, like a voice meter
                        readonly property real weight: 1 - Math.abs(index - 3) / 4
                        width: 3
                        height: 4 + Math.min(1, level.peak * 2.2) * 20 * weight
                        radius: 1.5
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.accent
                        Behavior on height { NumberAnimation { duration: 70 } }
                    }
                }
            }

            Icon {
                visible: Dictation.phase === "transcribing"
                text: "progress_activity"
                size: 18
                color: Theme.accent
                RotationAnimation on rotation {
                    running: Dictation.phase === "transcribing"
                    from: 0
                    to: 360
                    duration: 900
                    loops: Animation.Infinite
                }
            }
            Icon {
                visible: Dictation.phase === "done" || Dictation.phase === "error"
                text: Dictation.phase === "done" ? "check_circle" : "error"
                fill: true
                size: 18
                color: Dictation.phase === "done" ? Theme.accent2 : Theme.red
            }

            Label {
                Layout.maximumWidth: 380
                elide: Text.ElideRight
                font.pixelSize: 13
                text: {
                    switch (Dictation.phase) {
                    case "listening":
                        return "Listening  ·  " + Math.floor(Dictation.seconds / 60) + ":" + String(Dictation.seconds % 60).padStart(2, "0");
                    case "transcribing":
                        return "Transcribing…";
                    case "done":
                        return (Dictation.typeIntoApp ? "Typed: " : "Copied: ") + Dictation.lastText;
                    default:
                        return Dictation.error;
                    }
                }
            }

            Rectangle {
                visible: Dictation.phase === "listening"
                implicitHeight: 20
                implicitWidth: langLabel.implicitWidth + 12
                radius: 6
                color: Qt.alpha(Theme.text, 0.08)
                Label {
                    id: langLabel
                    anchors.centerIn: parent
                    text: Dictation.language === "auto" ? "AUTO" : Dictation.language.toUpperCase()
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    color: Theme.subtext
                }
            }

            BarButton {
                visible: Dictation.phase === "listening"
                implicitWidth: 30
                implicitHeight: 30
                radius: 15
                color: Theme.accent
                onClicked: Dictation.stop()
                Icon { text: "check"; size: 18; color: Theme.accentText }
            }
            BarButton {
                visible: Dictation.phase === "listening"
                implicitWidth: 30
                implicitHeight: 30
                radius: 15
                onClicked: Dictation.cancel()
                Icon { text: "close"; size: 18; color: Theme.subtext }
            }
        }
    }
}
