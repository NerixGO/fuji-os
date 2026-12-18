// Alt+Tab window switcher (KDE / macOS style).
// Hyprland sends the global shortcuts quickshell:alttab-next / alttab-prev on Alt+Tab / Alt+Shift+Tab;
// releasing Alt focuses the selected window. Windows of the same app get a stable number badge.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    property bool open: false
    property var windows: [] // [{ address, title, workspace, num, icon }] in most-recently-used order
    property int current: 0
    property int pendingStep: 0
    property bool loading: false        // window list is being read
    property bool confirmPending: false // Alt was released before the list arrived (quick tap)

    readonly property color accent: "#33ccff"
    readonly property color accent2: "#00ff99"

    function show(step) {
        if (open) {
            move(step);
            return;
        }
        pendingStep = step;
        confirmPending = false;
        loading = true;
        clients.running = true;
    }

    function move(step) {
        if (windows.length > 0)
            current = (current + step + windows.length) % windows.length;
    }

    function confirm() {
        if (!open) {
            // Quick Alt+Tab tap: Alt came up before the list was ready; switch once it arrives
            if (loading)
                confirmPending = true;
            return;
        }
        const w = windows[current];
        open = false;
        if (!w)
            return;
        // Minimized (title bar's yellow button) or hidden by Show Desktop: bring it back here first
        if (w.hidden) {
            const ws = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1;
            Hyprland.dispatch(`hl.dsp.window.move({ workspace = ${ws}, window = "address:${w.address}" })`);
        }
        ShellState.focusWindow(w.address);
    }

    function iconFor(cls) {
        const entry = DesktopEntries.byId(cls) || DesktopEntries.heuristicLookup(cls);
        return Apps.icon(entry ? entry.icon : cls);
    }

    function load(text) {
        let list;
        loading = false;
        try {
            list = JSON.parse(text).filter(c => c.mapped);
        } catch (e) {
            return;
        }
        if (list.length === 0)
            return;
        loading = true; // (set back to false once shown)

        // Number windows of the same app by creation order, so a window keeps its number
        const byClass = {};
        for (const c of list) {
            if (!byClass[c.class])
                byClass[c.class] = [];
            byClass[c.class].push(c);
        }
        for (const cls in byClass) {
            const group = byClass[cls].sort((a, b) => a.stableId - b.stableId);
            group.forEach((c, i) => c.num = group.length > 1 ? i + 1 : 0);
        }

        list.sort((a, b) => a.focusHistoryID - b.focusHistoryID);
        windows = list.map(c => ({
                    address: c.address,
                    title: c.title,
                    workspace: c.workspace.name,
                    hidden: c.workspace.name === "special:minimized" || c.workspace.name === "special:desktop",
                    num: c.num,
                    icon: iconFor(c.class)
                }));
        current = 0;
        open = true;
        loading = false;
        move(pendingStep); // start on the previous window, like KDE / macOS
        if (confirmPending) {
            confirmPending = false;
            confirm();
        }
    }

    // Desktop entries load lazily; touch them at startup so icon lookups work on the first Alt+Tab
    Component.onCompleted: DesktopEntries.applications.values.length

    Process {
        id: clients
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root.load(this.text)
        }
    }

    GlobalShortcut {
        name: "alttab-next"
        description: "Alt+Tab: next window"
        onPressed: root.show(1)
    }

    GlobalShortcut {
        name: "alttab-prev"
        description: "Alt+Tab: previous window"
        onPressed: root.show(-1)
    }

    // Fallback for Hyprland's Alt-release bind, in case the key release never reaches the switcher
    IpcHandler {
        target: "alttab"
        function confirm(): void {
            root.confirm();
        }
        function cancel(): void {
            root.open = false;
        }
    }

    PanelWindow {
        id: panel
        GrabWhileOpen { on: root.open; windows: [panel]; onOutsideClick: root.open = false }

        visible: root.open
        screen: {
            const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === name)
                    return Quickshell.screens[i];
            return null;
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "alttab"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        implicitWidth: box.implicitWidth
        implicitHeight: box.implicitHeight

        onVisibleChanged: if (visible) box.forceActiveFocus()

        Rectangle {
            id: box

            anchors.fill: parent
            implicitWidth: layout.implicitWidth + 40
            implicitHeight: layout.implicitHeight + 36
            radius: 20
            color: "#e61e1e2e"
            border.color: "#33ffffff"
            border.width: 1
            focus: true

            Keys.onReleased: e => {
                if (e.key === Qt.Key_Alt)
                    root.confirm();
            }
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Escape)
                    root.open = false;
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)
                    root.confirm();
                else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Right)
                    root.move(1);
                else if (e.key === Qt.Key_Backtab || e.key === Qt.Key_Left)
                    root.move(-1);
            }

            ColumnLayout {
                id: layout

                anchors.centerIn: parent
                spacing: 12

                Flow {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.min(root.windows.length * 222 - 12, (panel.screen ? panel.screen.width : 1280) - 120)
                    spacing: 10

                    Repeater {
                        model: root.windows

                        // Card: live preview of the window (captured when the switcher opens), app icon,
                        // number badge for several windows of the same app
                        delegate: Item {
                            id: card

                            required property var modelData
                            required property int index
                            readonly property bool selected: index === root.current
                            readonly property var toplevel: {
                                const t = Hyprland.toplevels.values.find(t => ("0x" + t.address) === modelData.address || t.address === modelData.address);
                                return t && t.wayland ? t.wayland : null;
                            }

                            width: 210
                            height: 150

                            Rectangle {
                                anchors.fill: parent
                                radius: 16
                                // Minimized / hidden windows: yellow, so they stand out
                                color: card.selected ? "#2633ccff" : card.modelData.hidden ? "#26febc2e" : "#0dffffff"
                                border.color: card.selected ? root.accent : card.modelData.hidden ? "#99febc2e" : "#14ffffff"
                                border.width: card.selected ? 2 : 1
                                scale: card.selected ? 1 : 0.96
                                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                                ClippingRectangle {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    radius: 10
                                    color: "#0b0b12"

                                    ScreencopyView {
                                        id: preview
                                        anchors.fill: parent
                                        captureSource: root.open ? card.toplevel : null
                                        live: false
                                        constraintSize: Qt.size(width, height)
                                    }

                                    // No preview (minimized, no permission yet…): big icon instead
                                    IconImage {
                                        visible: !preview.hasContent
                                        anchors.centerIn: parent
                                        implicitSize: 56
                                        source: card.modelData.icon
                                    }
                                }

                                // App icon on the preview
                                Rectangle {
                                    visible: preview.hasContent
                                    anchors.left: parent.left
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 12
                                    width: 34
                                    height: 34
                                    radius: 10
                                    color: "#e6161622"
                                    IconImage {
                                        anchors.centerIn: parent
                                        implicitSize: 24
                                        source: card.modelData.icon
                                    }
                                }
                            }

                            Rectangle {
                                visible: card.modelData.hidden
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.margins: 12
                                implicitWidth: hiddenLabel.implicitWidth + 12
                                implicitHeight: 18
                                radius: 6
                                color: "#febc2e"
                                Text {
                                    id: hiddenLabel
                                    anchors.centerIn: parent
                                    text: "Minimized"
                                    color: "#3d2a00"
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }

                            Rectangle {
                                visible: card.modelData.num > 0
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: 12
                                width: 22
                                height: 22
                                radius: 11
                                color: root.accent2

                                Text {
                                    anchors.centerIn: parent
                                    text: card.modelData.num
                                    color: "#1e1e2e"
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                // positionChanged, not entered: a cursor already resting where the
                                // switcher appears shouldn't change the selection
                                onPositionChanged: root.current = index
                                onClicked: root.confirm()
                            }
                        }
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: 600
                    elide: Text.ElideRight
                    text: root.windows[root.current] ? root.windows[root.current].title : ""
                    color: "#cdd6f4"
                    font.pixelSize: 14
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.windows[root.current] ? "Workspace " + root.windows[root.current].workspace : ""
                    color: "#7f849c"
                    font.pixelSize: 11
                }
            }
        }
    }
}
