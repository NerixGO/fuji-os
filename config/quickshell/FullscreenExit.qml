import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

// Leave fullscreen with the mouse (Fuji Settings → Windows → Fullscreen). While a screen shows a
// fullscreen window, rest the pointer in that screen's top-right corner for half a second: an
// "Exit fullscreen" button slides in there, which still has to be clicked. Games that capture the
// pointer (CS2, …) keep it in the middle of the screen, so this never triggers by accident.
//
// The pointer position is polled (only while something is fullscreen) instead of using a tiny
// hover area: a pointer pushed against the screen edge doesn't move, so hover never registered.
Scope {
    id: root

    property var fullscreenMonitors: [] // [{ name, x, y, w, h }] of screens showing a fullscreen window
    property string openOn: ""          // monitor whose button is showing
    property real restSince: 0
    property string restingOn: ""
    property real leftAt: 0

    Process {
        id: query
        command: ["sh", "-c", "hyprctl monitors -j; echo '#'; hyprctl workspaces -j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const [mons, wss] = this.text.split("\n#\n").map(t => JSON.parse(t));
                    const full = new Set(wss.filter(w => w.hasfullscreen).map(w => w.id));
                    root.fullscreenMonitors = mons.filter(m => full.has(m.activeWorkspace.id)).map(m => {
                        const rot = m.transform % 2 === 1;
                        return { name: m.name, x: m.x, y: m.y, w: (rot ? m.height : m.width) / m.scale, h: (rot ? m.width : m.height) / m.scale };
                    });
                    if (!root.fullscreenMonitors.some(m => m.name === root.openOn))
                        root.openOn = "";
                } catch (e) {}
            }
        }
    }
    Timer { id: refresh; interval: 80; onTriggered: query.running = true }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["fullscreen", "workspace", "workspacev2", "focusedmon", "closewindow", "openwindow", "movewindow", "movewindowv2", "monitoradded", "monitorremoved"].includes(event.name))
                refresh.restart();
        }
    }
    Component.onCompleted: query.running = true

    IpcHandler {
        target: "fullscreenExit"
        function status(): string {
            return JSON.stringify({ enabled: Settings.windows.fullscreenCorner, fullscreen: root.fullscreenMonitors, openOn: root.openOn, resting: root.restingOn });
        }
        function open(): void { // show the button on the focused screen (testing / other triggers)
            const m = Hyprland.focusedMonitor;
            if (m) root.openOn = m.name;
        }
    }

    // Where the pointer is (only polled while a screen is fullscreen)
    Process {
        id: cursor
        command: ["hyprctl", "cursorpos"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [x, y] = this.text.split(",").map(v => parseFloat(v));
                const now = Date.now();
                // Button showing: keep it while the pointer is in its corner area, hide ~0.6 s after leaving
                if (root.openOn !== "") {
                    const o = root.fullscreenMonitors.find(m => m.name === root.openOn);
                    const near = o && x >= o.x + o.w - 250 && x <= o.x + o.w && y >= o.y && y <= o.y + 80;
                    if (near)
                        root.leftAt = 0;
                    else if (!root.leftAt)
                        root.leftAt = now;
                    else if (now - root.leftAt > 600)
                        root.openOn = "", root.leftAt = 0;
                    return;
                }
                const m = root.fullscreenMonitors.find(m => x >= m.x + m.w - 6 && x <= m.x + m.w && y >= m.y && y <= m.y + 5);
                if (!m) {
                    root.restingOn = "";
                    return;
                }
                if (root.restingOn !== m.name) {
                    root.restingOn = m.name;
                    root.restSince = now;
                } else if (now - root.restSince >= 450) {
                    root.openOn = m.name;
                    root.restingOn = "";
                }
            }
        }
    }
    Timer {
        interval: 150
        repeat: true
        running: Settings.windows.fullscreenCorner && root.fullscreenMonitors.length > 0
        onTriggered: cursor.running = true
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: corner

            required property var modelData
            readonly property bool open: root.openOn === modelData.name

            screen: modelData
            visible: open || hideAnim.running
            anchors { top: true; right: true }
            implicitWidth: 240
            implicitHeight: 70
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "fullscreen-exit"

            Rectangle {
                id: button
                anchors { right: parent.right; top: parent.top; margins: 10 }
                width: 214
                height: 46
                radius: 14
                opacity: corner.open ? 1 : 0
                color: Theme.surface
                border.width: 1
                border.color: Qt.alpha(Theme.accent, 0.6)
                scale: buttonMouse.pressed ? 0.96 : 1
                Behavior on scale { NumberAnimation { duration: 90 } }
                Behavior on opacity { NumberAnimation { id: hideAnim; duration: 180 } }
                transform: Translate {
                    y: corner.open ? 0 : -24
                    Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                }
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 8
                    Icon { text: "fullscreen_exit"; size: 20; color: Theme.accent }
                    Label { text: "Exit fullscreen"; font.pixelSize: 13; font.weight: Font.DemiBold }
                }
                MouseArea {
                    id: buttonMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.openOn = "";
                        // The fullscreen window of this screen: focus the screen, then toggle fullscreen off
                        Hyprland.dispatch(`hl.dsp.focus({ monitor = "${corner.modelData.name}" })`);
                        Hyprland.dispatch("hl.dsp.window.fullscreen()");
                        refresh.restart();
                    }
                }
            }
        }
    }
}
