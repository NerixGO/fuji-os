import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Right-click menu for the desktop and empty parts of the bar (one per screen).
// Opened with ShellState.showMenu(screenName, x, y); any click or Esc closes it.
PanelWindow {
    id: menu
    GrabWhileOpen { on: menu.visible; windows: [menu]; onOutsideClick: ShellState.menuScreen = "" }

    required property var modelData

    visible: ShellState.menuScreen === modelData.name
    screen: modelData
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "menu"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    onVisibleChanged: {
        ShellState.refreshPointer();
        if (visible)
            card.forceActiveFocus();
    }

    function close() {
        ShellState.menuScreen = "";
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: menu.close()
    }

    Rectangle {
        id: card

        x: Math.max(8, Math.min(ShellState.menuPos.x, menu.width - width - 8))
        y: Math.max(8, Math.min(ShellState.menuPos.y, menu.height - height - 8))
        width: 236
        height: col.implicitHeight + 12
        radius: 14
        color: Theme.surface
        border.color: Theme.border
        border.width: 1
        focus: true
        Keys.onEscapePressed: menu.close()

        // Quick pop
        scale: menu.visible ? 1 : 0.94
        opacity: menu.visible ? 1 : 0
        transformOrigin: Item.TopLeft
        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 90 } }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
        }

        ColumnLayout {
            id: col
            x: 6
            y: 6
            width: parent.width - 12
            spacing: 1

            Item_ { icon: "apps"; label: "Apps"; hint: "Super"; run: () => Quickshell.execDetached(["qs", "ipc", "call", "launcher", "toggle"]) }
            Item_ { icon: "terminal"; label: "Terminal"; hint: "Super+Enter"; run: () => Quickshell.execDetached(["kitty"]) }
            Item_ { icon: "screenshot_region"; label: "Screenshot"; hint: "Print"; run: () => Capture.shot("area") }
            Sep {}
            Item_ { icon: "wallpaper"; label: "Change wallpaper…"; run: () => { Wallpaper.refresh(); Wallpaper.pickerOpen = true; } }
            Item_ { icon: "skip_next"; label: "Next wallpaper"; run: () => Wallpaper.next() }
            Sep {}
            Item_ { icon: "do_not_disturb_on"; label: "Do not disturb"; toggle: true; on: Notifs.dnd; run: () => Notifs.setDnd(!Notifs.dnd) }
            Item_ { icon: "nightlight"; label: "Night light"; toggle: true; on: Displays.nightMode; visibleIf: Displays.nightAvailable; run: () => Displays.nightMode = !Displays.nightMode }
            Sep {}
            Item_ { icon: "desktop_windows"; label: "Display settings"; run: () => ShellState.togglePanel("display") }
            Item_ { icon: "lock"; label: "Lock"; hint: "Super+L"; run: () => Idle.lockNow() }
        }
    }

    component Sep: Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 3
        Layout.bottomMargin: 3
        implicitHeight: 1
        color: Theme.border
    }

    component Item_: Rectangle {
        id: it

        property string icon
        property string label
        property string hint: ""
        property bool toggle: false
        property bool on: false
        property bool visibleIf: true
        property var run

        visible: visibleIf
        Layout.fillWidth: true
        implicitHeight: 32
        radius: 8
        color: itArea.containsMouse ? Qt.alpha(Theme.accent, 0.14) : "transparent"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 9
            anchors.rightMargin: 9
            spacing: 10

            Icon { text: it.icon; size: 16; color: itArea.containsMouse ? Theme.accent : Theme.subtext; fill: it.toggle && it.on }
            Label { Layout.fillWidth: true; text: it.label; color: itArea.containsMouse ? Theme.accent : Theme.text }
            Label { visible: it.hint !== ""; text: it.hint; font.pixelSize: 10; color: Theme.dim }
            Rectangle {
                visible: it.toggle
                implicitWidth: 28
                implicitHeight: 16
                radius: 8
                color: it.on ? Theme.accent : Theme.dim
                Rectangle {
                    x: it.on ? parent.width - width - 2 : 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12
                    height: 12
                    radius: 6
                    color: it.on ? Theme.accentText : Theme.text
                }
            }
        }

        MouseArea {
            id: itArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                // Switches stay open so you see them flip; everything else closes the menu
                if (!it.toggle)
                    menu.close();
                it.run();
            }
        }
    }
}
