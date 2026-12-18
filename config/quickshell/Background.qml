import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Wallpaper for one screen (crossfades on change) + right-click desktop menu
PanelWindow {
    id: bg

    required property var modelData

    screen: modelData
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "#0b0b12"
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "wallpaper"

    // Two images, crossfading: the new one loads underneath, then fades in over the old
    property bool showA: true

    Connections {
        target: Wallpaper
        function onCurrentChanged() {
            if (bg.showA)
                imgB.source = "file://" + Wallpaper.current;
            else
                imgA.source = "file://" + Wallpaper.current;
        }
    }

    Image {
        id: imgA
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize.width: bg.width * (bg.screen ? bg.screen.devicePixelRatio : 1)
        source: Wallpaper.current !== "" ? "file://" + Wallpaper.current : ""
        opacity: bg.showA ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }
        onStatusChanged: if (status === Image.Ready && !bg.showA && source.toString().endsWith(Wallpaper.current)) bg.showA = true
    }

    Image {
        id: imgB
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize.width: bg.width * (bg.screen ? bg.screen.devicePixelRatio : 1)
        opacity: bg.showA ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 600; easing.type: Easing.InOutQuad } }
        onStatusChanged: if (status === Image.Ready && bg.showA && source.toString().endsWith(Wallpaper.current)) bg.showA = false
    }

    // Right click: the shared desktop / bar menu (ContextMenu.qml)
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton | Qt.LeftButton
        onPressed: mouse => {
            if (mouse.button === Qt.RightButton)
                ShellState.showMenu(bg.screen.name, mouse.x, mouse.y);
            else
                ShellState.menuScreen = "";
        }
    }
}
