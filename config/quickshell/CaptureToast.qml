import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// After a screenshot / recording: a small toast in the bottom-right corner — thumbnail, "copied",
// Edit / Folder. Click it to open. Goes away by itself (stays while the mouse is on it).
PanelWindow {
    id: toast

    property bool showing: false

    screen: {
        const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        return Quickshell.screens.find(s => s.name === name) || null;
    }
    visible: showing || card.opacity > 0
    anchors.bottom: true
    anchors.right: true
    margins.bottom: 16
    margins.right: 16
    implicitWidth: card.width + 8
    implicitHeight: card.height + 8
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: card }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property bool image: Capture.toastKind === "image"

    Connections {
        target: Capture
        function onToastStampChanged() {
            toast.showing = true;
            hideLater.restart();
        }
    }
    Timer { id: hideLater; interval: 3200; onTriggered: if (!hover.hovered) toast.showing = false }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: row.implicitWidth + 16
        height: 60
        radius: 16
        color: Qt.rgba(0.075, 0.075, 0.115, 0.96)
        border.width: 1
        border.color: Qt.alpha(Theme.accent, 0.3)
        opacity: toast.showing ? 1 : 0
        scale: toast.showing ? 1 : 0.94
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        HoverHandler { id: hover; onHoveredChanged: if (!hovered) hideLater.restart() }

        MouseArea { // click: open it
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                Capture.act("open", Capture.toastFile);
                toast.showing = false;
            }
        }

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 10
            Rectangle {
                implicitWidth: 64
                implicitHeight: 44
                radius: 8
                color: Qt.rgba(1, 1, 1, 0.06)
                clip: true
                Image {
                    anchors.fill: parent
                    visible: toast.image
                    source: toast.image && Capture.toastFile ? "file://" + Capture.toastFile : ""
                    sourceSize.width: 128
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                    asynchronous: true
                }
                Icon { anchors.centerIn: parent; visible: !toast.image; text: "movie"; size: 20; color: Theme.subtext }
            }
            ColumnLayout {
                spacing: 0
                Label { text: toast.image ? "Screenshot copied" : "Recording saved"; font.pixelSize: 12; font.weight: Font.DemiBold }
                Label { text: "Click to open"; font.pixelSize: 10; color: Theme.subtext }
            }
            Repeater {
                model: toast.image ? [["edit", "edit"], ["folder_open", "folder"]] : [["folder_open", "folder"]]
                delegate: BarButton {
                    required property var modelData
                    implicitWidth: 28
                    implicitHeight: 28
                    radius: 14
                    color: Qt.rgba(1, 1, 1, 0.06)
                    hoverColor: Qt.rgba(1, 1, 1, 0.14)
                    onClicked: {
                        Capture.act(modelData[1], Capture.toastFile);
                        toast.showing = false;
                    }
                    Icon { text: modelData[0]; size: 15; color: Theme.text }
                }
            }
        }
    }
}
