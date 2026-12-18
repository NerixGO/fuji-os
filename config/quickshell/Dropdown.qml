import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// Panel that drops down under a bar item. Only one is open at a time (ShellState.openPanel).
// It's a layer window covering the screen below the bar: clicking anywhere outside the card
// closes it, while clicks on the bar still reach the bar.
// While open it holds a Hyprland focus grab (with the bar): windows under the panel can't be
// grabbed by their borders / title bar through it, and a click outside closes the panel.
PanelWindow {
    id: popup

    required property Item target
    required property string name
    required property var barWindow
    property bool alignRight: true
    property bool centered: false // center on the screen instead of under the button
    property int panelWidth: Theme.panelWidth
    readonly property int padding: 16
    default property alias content: column.data

    property real cardX: 0

    // Open state, and the 0 → 1 animation progress. The window stays mapped until the closing
    // animation is done, and the opening animation starts only once the window exists (started
    // together, the first frames went into creating the surface and it looked jumpy).
    readonly property bool open: ShellState.openPanel === name && barWindow !== null && barWindow.screen.name === ShellState.openScreen
    property real progress: 0

    function placeCard() {
        if (!target)
            return;
        const pos = target.mapToItem(null, 0, 0);
        const left = Theme.barMargin + pos.x;
        const x = centered ? (width - card.width) / 2 : alignRight ? left + target.width - card.width : left + (target.width - card.width) / 2;
        cardX = Math.max(8, Math.min(width - card.width - 8, x));
    }

    visible: open || progress > 0
    screen: barWindow ? barWindow.screen : null
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    margins.top: Theme.barTop + Theme.barHeight
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "panel"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    onOpenChanged: {
        if (open) {
            closeAnim.stop();
            placeCard();
            grabLater.restart();
            Qt.callLater(() => { if (popup.open) openAnim.restart(); });
        } else {
            grab.active = false;
            openAnim.stop();
            closeAnim.restart();
        }
    }
    onVisibleChanged: ShellState.refreshPointer()
    onWidthChanged: if (visible) placeCard()

    NumberAnimation { id: openAnim; target: popup; property: "progress"; to: 1; duration: 200; easing.type: Easing.OutCubic }
    NumberAnimation { id: closeAnim; target: popup; property: "progress"; to: 0; duration: 120; easing.type: Easing.InCubic }

    // While closing, clicks already go through to what's under it
    mask: open ? null : noInput
    Region { id: noInput }

    // Focus grab, a moment after opening (started right away it ended at once): while it's held,
    // Hyprland and the title-bar plugin leave windows under the panel alone
    HyprlandFocusGrab {
        id: grab
        windows: [popup, popup.barWindow]
        onCleared: if (popup.open) ShellState.openPanel = ""
    }
    Timer {
        id: grabLater
        interval: 60
        onTriggered: grab.active = popup.open
    }

    // Click outside the card: close
    MouseArea {
        anchors.fill: parent
        onClicked: ShellState.openPanel = ""
    }

    // Soft shadow under the card (a few faint layers: no blur needed)
    Repeater {
        model: 3
        Rectangle {
            required property int index
            x: card.x - (index + 1) * 2
            y: card.y + 4 - index * 1 + (index + 1) * 2
            width: card.width + (index + 1) * 4
            height: card.height + (index + 1) * 2
            radius: card.radius + (index + 1) * 2
            color: Qt.rgba(0, 0, 0, 0.16 - index * 0.04)
            opacity: card.opacity
        }
    }

    Rectangle {
        id: card

        x: Math.max(8, Math.min(popup.width - width - 8, popup.cardX)) // a panel that gets wider stays on screen
        y: 8 - (1 - popup.progress) * 10
        width: popup.panelWidth + popup.padding * 2
        height: column.implicitHeight + popup.padding * 2
        radius: 22
        color: Qt.rgba(0.075, 0.075, 0.115, Math.max(0.96, Settings.theme.panelOpacity))
        border.color: Qt.alpha(Theme.accent, 0.22)
        border.width: 1
        opacity: popup.progress
        scale: 0.97 + 0.03 * popup.progress
        transformOrigin: Item.Top
        // While it moves, draw it as one picture (cheap, smooth); sharp text again once it's still
        layer.enabled: popup.progress > 0 && popup.progress < 1
        layer.smooth: true

        // Faint theme glow at the top
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1 }
            height: Math.min(140, parent.height / 2)
            radius: parent.radius - 1
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.10) }
                GradientStop { position: 1; color: "transparent" }
            }
        }

        // Swallow clicks on the card itself
        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            id: column
            x: popup.padding
            y: popup.padding
            width: popup.panelWidth
            spacing: 9
        }
    }
}
