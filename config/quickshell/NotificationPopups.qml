import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Notifications

// Pop-up notifications, top right under the bar. They hide after a few seconds (hover pauses it;
// critical ones stay) but remain in the bell's list.
PanelWindow {
    id: window

    visible: Notifs.popups.length > 0
    screen: {
        const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        for (let i = 0; i < Quickshell.screens.length; i++)
            if (Quickshell.screens[i].name === name)
                return Quickshell.screens[i];
        return null;
    }
    // Corner from Fuji Settings → Notifications
    readonly property string position: Settings.notifications.position
    readonly property bool atTop: position.startsWith("top")
    readonly property bool atRight: position.endsWith("right")
    readonly property bool centered: position.endsWith("center")
    anchors {
        top: window.atTop
        bottom: !window.atTop
        right: window.atRight
        left: !window.atRight && !window.centered
    }
    margins {
        top: Theme.barTop + Theme.barHeight + 8
        bottom: 16
        right: Theme.barMargin
        left: Theme.barMargin
    }
    implicitWidth: 360
    implicitHeight: column.implicitHeight
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "notifications"

    // While the pointer is over a pop-up, hold Hyprland's pointer (a focus grab): windows under it
    // can't be dragged or resized through it. Released as soon as the pointer leaves.
    HoverHandler { id: popHover }
    GrabWhileOpen {
        on: popHover.hovered && window.visible
        windows: [window]
    }

    ColumnLayout {
        id: column
        width: parent.width
        spacing: 8

        Repeater {
            model: Notifs.popups

            delegate: NotificationCard {
                id: toast

                required property var modelData

                notification: modelData
                time: {
                    const it = Notifs.items.find(i => i.n === modelData);
                    return it ? it.time : new Date();
                }
                popup: true
                onClosed: Notifs.dismiss(modelData)

                HoverHandler {
                    id: hover
                }

                // Slide in from the nearest side (from above when centered)
                transform: Translate {
                    id: slide
                    x: window.centered ? 0 : window.atRight ? 380 : -380
                    y: window.centered ? (window.atTop ? -40 : 40) : 0
                }
                Component.onCompleted: slideIn.start()
                NumberAnimation {
                    id: slideIn
                    target: slide
                    properties: "x,y"
                    to: 0
                    duration: 260
                    easing.type: Easing.OutCubic
                }

                // Countdown (paused while hovered); critical ones stay
                // Always your pop-up time (Fuji Settings → Notifications), whatever the app asks for
                readonly property int lifetime: Settings.notifications.timeout * 1000
                property int elapsed: 0
                Timer {
                    running: (!toast.critical || !Settings.notifications.criticalStay) && !hover.hovered
                    repeat: true
                    interval: 50
                    onTriggered: {
                        toast.elapsed += interval;
                        toast.remaining = Math.max(0, 1 - toast.elapsed / toast.lifetime);
                        if (toast.elapsed >= toast.lifetime)
                            Notifs.hidePopup(toast.modelData);
                    }
                }
            }
        }
    }
}
