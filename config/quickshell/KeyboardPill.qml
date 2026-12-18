import QtQuick
import QtQuick.Layouts

// Current keyboard layout, always visible (outside the auto-hiding status icons).
// Left click = next layout, right click = layout list.
Pill {
    id: root

    required property var barWindow

    BarButton {
        id: kbButton
        implicitWidth: kbLabel.implicitWidth + 14
        active: ShellState.openPanel === "keyboard"
        onClicked: mouse => mouse.button === Qt.RightButton ? ShellState.togglePanel("keyboard") : Keyboard.next()

        Label { id: kbLabel; text: Keyboard.activeCode.toUpperCase(); font.weight: Font.Bold; font.letterSpacing: 0.4 }

        Dropdown {
            name: "keyboard"
            target: kbButton
            barWindow: root.barWindow
            KeyboardPanel { active: ShellState.openPanel === "keyboard" }
        }
    }
}
