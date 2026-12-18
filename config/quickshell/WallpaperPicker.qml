import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Wallpaper picker: thumbnails of ~/Pictures/wallpaper; click to apply (crossfades)
PanelWindow {
    id: window
    GrabWhileOpen { on: Wallpaper.pickerOpen; windows: [window]; onOutsideClick: Wallpaper.pickerOpen = false }

    visible: Wallpaper.pickerOpen
    screen: {
        const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        for (let i = 0; i < Quickshell.screens.length; i++)
            if (Quickshell.screens[i].name === name)
                return Quickshell.screens[i];
        return null;
    }
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "launcher"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Rectangle {
        anchors.fill: parent
        color: "#59000000"
        MouseArea {
            anchors.fill: parent
            onClicked: Wallpaper.pickerOpen = false
        }
    }

    Rectangle {
        id: card

        anchors.centerIn: parent
        width: Math.min(900, window.width - 80)
        height: Math.min(620, window.height - 80)
        radius: 24
        color: Theme.surface
        border.color: Theme.border
        border.width: 1
        focus: true
        Keys.onEscapePressed: Wallpaper.pickerOpen = false

        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Icon { text: "wallpaper"; size: 22; color: Theme.accent }
                Label { Layout.fillWidth: true; text: "Wallpaper"; font.pixelSize: 16; font.weight: Font.DemiBold }
                BarButton {
                    implicitHeight: 30
                    onClicked: {
                        Wallpaper.pickerOpen = false;
                        Quickshell.execDetached(["dolphin", Wallpaper.folder]);
                    }
                    Icon { text: "folder_open"; size: 16; color: Theme.subtext }
                    Label { text: "Open folder"; font.pixelSize: 11; color: Theme.subtext }
                }
                BarButton {
                    implicitWidth: 30
                    implicitHeight: 30
                    onClicked: Wallpaper.pickerOpen = false
                    Icon { text: "close"; size: 18; color: Theme.subtext }
                }
            }

            GridView {
                id: grid

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                cellWidth: Math.floor(width / 3)
                cellHeight: Math.floor(cellWidth * 0.62)
                model: Wallpaper.files
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: tile

                    required property string modelData
                    readonly property bool current: modelData === Wallpaper.current

                    width: grid.cellWidth
                    height: grid.cellHeight

                    Rectangle {
                        id: frame
                        anchors.fill: parent
                        anchors.margins: 6
                        radius: 14
                        color: Theme.surface2
                        border.width: tile.current ? 2 : 1
                        border.color: tile.current ? Theme.accent : tileArea.containsMouse ? Qt.alpha(Theme.accent, 0.5) : Theme.border
                        scale: tileArea.containsMouse ? 1.02 : 1
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                        Image {
                            anchors.fill: parent
                            anchors.margins: 3
                            source: "file://" + tile.modelData
                            sourceSize.width: 400
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            layer.enabled: true
                            layer.effect: null
                            clip: true
                        }

                        Rectangle {
                            visible: tile.current
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 10
                            width: 24
                            height: 24
                            radius: 12
                            color: Theme.accent
                            Icon { anchors.centerIn: parent; text: "check"; size: 16; color: Theme.accentText }
                        }
                    }

                    MouseArea {
                        id: tileArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Wallpaper.set(tile.modelData);
                            Wallpaper.pickerOpen = false; // done: close, the new one fades in
                        }
                    }
                }

                Label {
                    anchors.centerIn: parent
                    visible: Wallpaper.files.length === 0
                    text: "Put pictures in ~/Pictures/wallpaper"
                    color: Theme.subtext
                }
            }
        }
    }
}
