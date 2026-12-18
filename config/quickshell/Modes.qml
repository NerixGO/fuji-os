import QtQuick
import QtQuick.Layouts
import Quickshell

// Chips for the Hyprland modes: Super+Shift+T floating, Super+Shift+Backspace max. Click to turn off.
Pill {
    visible: ShellState.floatMode || ShellState.maxMode
    spacing: 4

    Repeater {
        model: [
            { on: ShellState.floatMode, icon: "picture_in_picture", label: "Floating", color: Theme.accent, toggle: "toggleFloatMode()" },
            { on: ShellState.maxMode, icon: "fullscreen", label: "Max", color: Theme.accent2, toggle: "toggleMaxMode()" }
        ]

        delegate: Rectangle {
            required property var modelData

            visible: modelData.on
            implicitWidth: chip.implicitWidth + 14
            implicitHeight: 22
            radius: 7
            color: Qt.alpha(modelData.color, chipArea.containsMouse ? 0.28 : 0.16)

            MouseArea {
                id: chipArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Quickshell.execDetached(["hyprctl", "eval", modelData.toggle])
            }

            RowLayout {
                id: chip
                anchors.centerIn: parent
                spacing: 4
                Icon { text: modelData.icon; size: 14; color: modelData.color }
                Label { text: modelData.label; color: modelData.color; font.pixelSize: 11 }
            }
        }
    }
}
