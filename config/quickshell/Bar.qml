import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// Top bar, one per screen. Space is shared by priority so nothing overlaps: the right side always
// fits; media sits in the center only when it fits between the sides; the window title on the left
// gets what's left (and hides if that's too little). Narrow screens use a compact right side.
PanelWindow {
    id: bar

    required property var modelData
    required property var launcher

    readonly property bool compact: width < 1750
    readonly property int gap: 10

    screen: modelData
    anchors {
        top: true
        left: true
        right: true
    }
    margins {
        top: Theme.barTop
        left: Theme.barMargin
        right: Theme.barMargin
    }
    implicitHeight: Theme.barHeight
    color: "transparent"

    // ---- Auto-hiding status icons (Fuji Settings → Top bar) ----
    // They slide out while the cursor is on the bar (or the thin strip above it), stay while one of
    // their panels is open, and slide back shortly after the cursor leaves.
    readonly property bool hovered: barHover.hovered || edgeHover.hovered
    readonly property bool statusPanelOpen: ["dictation", "capture", "agent", "sound", "network", "bluetooth", "display", "battery", "notifications"].includes(ShellState.openPanel)
    // Also stays open while recording / dictating, so the red timer and mic are never hidden
    readonly property bool statusRevealed: !Settings.bar.autoHideStatus || hovered || hideDelay.running || statusPanelOpen || Capture.recording || Capture.saving || Dictation.phase === "listening" || Dictation.phase === "transcribing"
    onHoveredChanged: if (!hovered) hideDelay.restart()
    Timer { id: hideDelay; interval: 700 }
    HoverHandler { id: barHover }

    // The bar floats Theme.barTop below the screen edge; this strip makes the very top count as "on the bar"
    PanelWindow {
        screen: bar.modelData
        anchors { top: true; left: true; right: true }
        implicitHeight: Theme.barTop
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "bar-edge"
        HoverHandler { id: edgeHover }
    }

    // Space planning counts the status icons even while they're hidden, so nothing jumps around
    readonly property real rightPlanWidth: right.implicitWidth - statusSlot.implicitWidth + statusPill.implicitWidth
    WlrLayershell.namespace: "bar"

    // Space plan when it gets tight: 1) the window title shrinks to just its icon, 2) the song title
    // goes (♪ + controls stay), 3) the media controls hide. The right side always fits.
    readonly property real iconOnlyTitle: 0 // (no window title on the bar any more)
    // Left side without the title: launcher + workspaces, plus the hidden-windows pill when shown
    readonly property real leftWidth: leftFixed.implicitWidth + (hiddenPill.visible ? hiddenPill.implicitWidth + 6 : 0)
        + (leftTray.visible ? leftTray.implicitWidth + 6 : 0) + (leftLayout.visible ? leftLayout.implicitWidth + 6 : 0)
    readonly property real centerRoom: width - 2 * Math.max(rightPlanWidth, leftWidth + iconOnlyTitle + gap) - 2 * gap
    readonly property real mediaCompactWidth: media.compactWidth
    // "full" as soon as at least a bit of the song fits (the rest of a long title gets "…")
    readonly property string mediaMode: !media.hasPlayer ? "none"
        : centerRoom >= Math.min(media.fullWidth, mediaCompactWidth + 90) ? "full"
        : centerRoom >= mediaCompactWidth ? "compact" : "none"
    readonly property bool mediaFits: mediaMode !== "none"
    readonly property real mediaWidth: mediaMode === "full" ? Math.min(media.fullWidth, 430, centerRoom) : mediaMode === "compact" ? mediaCompactWidth : 0
    readonly property real titleRoom: (mediaFits ? (width - mediaWidth) / 2 : width - rightPlanWidth) - leftWidth - 2 * gap

    // Right click on empty bar space: the shared menu (items on top get their own clicks)
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onPressed: mouse => ShellState.showMenu(bar.screen.name, mouse.x + Theme.barMargin, mouse.y + Theme.barTop)
    }

    // ---- Left: launcher + workspaces, then the focused window ----
    RowLayout {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Pill {
            id: leftFixed
            spacing: 6

            // Scroll anywhere on this pill to switch workspaces
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => workspaces.scroll(event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x)
            }

            // Menu button: opens the Fuji menu (glows on hover)
            Item {
                Layout.leftMargin: 1
                implicitWidth: 24
                implicitHeight: 24
                scale: launcherArea.pressed ? 0.9 : launcherArea.containsMouse ? 1.08 : 1
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }

                Rectangle { // glow
                    anchors.centerIn: parent
                    width: 34
                    height: 34
                    radius: 17
                    color: Qt.alpha(Theme.accent, 0.35)
                    opacity: launcherArea.containsMouse ? 1 : 0
                    scale: launcherArea.containsMouse ? 1 : 0.6
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                }
                // Menu symbol: a round gradient button with the app-grid icon (round like the bar's ends).
                // While the menu is open it flips to the opposite: dark with a colored ✕.
                readonly property bool menuOpen: bar.launcher.open
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Qt.alpha(Theme.accent, 0.16)
                    border.width: 1
                    border.color: Qt.alpha(Theme.accent, 0.55)
                }
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    opacity: parent.menuOpen ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Theme.accent }
                        GradientStop { position: 1; color: Theme.accent2 }
                    }
                }
                Icon {
                    anchors.centerIn: parent
                    text: "grid_view"
                    size: 16
                    color: "#10101a"
                    opacity: parent.menuOpen ? 0 : 1
                    rotation: parent.menuOpen ? 90 : 0
                    scale: parent.menuOpen ? 0.5 : 1
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    Behavior on rotation { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                }
                Icon {
                    anchors.centerIn: parent
                    text: "close"
                    size: 17
                    color: Theme.accent
                    opacity: parent.menuOpen ? 1 : 0
                    rotation: parent.menuOpen ? 0 : -90
                    scale: parent.menuOpen ? 1 : 0.5
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    Behavior on rotation { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                }
                MouseArea {
                    id: launcherArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.launcher.toggle()
                    onDoubleClicked: bar.launcher.toggle()
                }
            }

            Rectangle { implicitWidth: 1; implicitHeight: 16; color: Theme.border }

            Workspaces { id: workspaces }
        }

        // Minimized / hidden windows, right before the focused window's title
        HiddenPill {
            id: hiddenPill
            barWindow: bar
        }

        // Apps in the tray (Discord, Telegram, Steam…) and the keyboard layout, after the workspaces
        Tray { id: leftTray }
        KeyboardPill { id: leftLayout; barWindow: bar }
    }

    // ---- Center: media (only when it fits) ----
    Media {
        id: media
        anchors.centerIn: parent
        maxWidth: bar.mediaMode === "full" ? bar.mediaWidth : 430
        barWindow: bar
        compact: bar.mediaMode === "compact"
        // A player that fits, or the small ♪ button when nothing plays
        visible: Settings.bar.media && (bar.mediaFits || (!media.hasPlayer && titleRoom > 80))
    }

    // ---- Right ----
    RowLayout {
        id: right
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Modes {}
        Item {
            id: statusSlot
            implicitHeight: Theme.barHeight
            // Collapsed: a small ••• handle; hovering the bar grows it into the full pill
            implicitWidth: bar.statusRevealed ? statusPill.implicitWidth : 34
            clip: true
            Behavior on implicitWidth { NumberAnimation { duration: 320; easing.type: Easing.OutQuart } }

            Rectangle { // the pill's background grows with the slot, so it reads as one morphing pill
                anchors.fill: parent
                radius: Theme.radius
                color: Theme.bg
                border.color: Theme.border
                border.width: 1
            }
            Row {
                anchors.centerIn: parent
                spacing: 3
                opacity: bar.statusRevealed ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 160 } }
                Repeater {
                    model: 3
                    Rectangle { width: 4; height: 4; radius: 2; color: Theme.subtext }
                }
            }

            StatusPill {
                id: statusPill
                barWindow: bar
                compact: bar.compact
                revealed: bar.statusRevealed
                color: "transparent" // the slot draws the (morphing) background
                border.width: 0
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                opacity: bar.statusRevealed ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }
        }
        Clock { barWindow: bar; compact: bar.compact }
    }
}
