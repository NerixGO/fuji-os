import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// A small pill near the bottom of the screen when a window mode changes (floating / tiling, max /
// normal): icon, name, hint. It fades out by itself and never takes clicks. Hyprland tells
// ShellState through `qs ipc call modes …` (hyprland.lua).
PanelWindow {
    id: osd

    property string icon: ""
    property string title: ""
    property string hint: ""
    property bool showing: false
    property bool ready: false // ignore the state being set at startup

    function show(icon, title, hint) {
        osd.icon = icon;
        osd.title = title;
        osd.hint = hint;
        showing = true;
        hideLater.restart();
    }

    screen: {
        const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        return Quickshell.screens.find(s => s.name === name) || null;
    }
    visible: showing || card.opacity > 0
    anchors.bottom: true
    margins.bottom: 70
    implicitWidth: card.width + 20
    implicitHeight: card.height + 20
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {} // clicks go to what's under it
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Timer { id: hideLater; interval: 1600; onTriggered: osd.showing = false }
    Timer { running: true; interval: 3000; onTriggered: osd.ready = true }

    Connections {
        target: ShellState
        function onFloatModeChanged() {
            if (osd.ready)
                ShellState.floatMode ? osd.show("picture_in_picture", "Floating mode", "New windows float") : osd.show("dashboard", "Tiling mode", "Windows tile again");
        }
        function onMaxModeChanged() {
            if (osd.ready)
                ShellState.maxMode ? osd.show("fullscreen", "Max mode", "Super+Tab switches windows") : osd.show("fullscreen_exit", "Normal mode", "Windows side by side");
        }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: row.implicitWidth + 28
        height: 52
        radius: 26
        color: Qt.rgba(0.075, 0.075, 0.115, 0.96)
        border.width: 1
        border.color: Qt.alpha(Theme.accent, 0.3)
        opacity: osd.showing ? 1 : 0
        scale: osd.showing ? 1 : 0.92
        Behavior on opacity { NumberAnimation { duration: 180 } }
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 12
            Rectangle {
                implicitWidth: 34
                implicitHeight: 34
                radius: 17
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.45) }
                    GradientStop { position: 1; color: Qt.alpha(Theme.accent2, 0.2) }
                }
                Icon { anchors.centerIn: parent; text: osd.icon; size: 18; fill: true; color: Theme.text }
            }
            ColumnLayout {
                spacing: 0
                Label { text: osd.title; font.pixelSize: 14; font.weight: Font.Bold }
                Label { visible: osd.hint !== ""; text: osd.hint; font.pixelSize: 11; color: Theme.subtext }
            }
        }
    }
}
