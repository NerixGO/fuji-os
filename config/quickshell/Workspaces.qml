import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets

// Workspaces: occupied ones show their number and the icons of the apps inside; the active one
// gets a gradient outline; empty ones are small dots. Click to switch, scroll to move.
RowLayout {
    id: root

    readonly property int count: {
        let max = 5;
        for (const ws of Hyprland.workspaces.values)
            if (ws.id > max && ws.id <= 10)
                max = ws.id;
        return max;
    }

    spacing: 3

    Repeater {
        model: root.count

        delegate: Item {
            id: slot

            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: Hyprland.workspaces.values.find(w => w.id === wsId) || null
            readonly property bool active: Hyprland.focusedWorkspace !== null && Hyprland.focusedWorkspace.id === wsId
            // Icons of the apps on this workspace (each app once, max 3)
            readonly property var apps: {
                if (!ws)
                    return [];
                const seen = [];
                for (const t of ws.toplevels.values) {
                    const id = t.wayland ? t.wayland.appId : (t.lastIpcObject && t.lastIpcObject.class) || "";
                    if (id !== "" && !seen.includes(id))
                        seen.push(id);
                }
                return seen.slice(0, 3);
            }
            readonly property bool occupied: apps.length > 0

            implicitWidth: occupied || active ? content.implicitWidth + 14 : 22 // (empty: a wider target)
            implicitHeight: 24

            Behavior on implicitWidth {
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }

            // Active: gradient outline around a tinted pill
            Rectangle {
                anchors.fill: parent
                radius: 8
                visible: slot.active
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Theme.accent }
                    GradientStop { position: 1; color: Theme.accent2 }
                }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: slot.active ? 1.5 : 0
                radius: slot.active ? 6.5 : 8
                visible: slot.occupied || slot.active
                color: slot.active ? Qt.tint("#1e2230", Qt.alpha(Theme.accent, 0.12)) : area.containsMouse ? Qt.alpha(Theme.text, 0.1) : Qt.alpha(Theme.text, 0.05)
                Behavior on color { ColorAnimation { duration: 160 } }
            }

            // Empty: dot
            Rectangle {
                visible: !slot.occupied && !slot.active
                anchors.centerIn: parent
                width: 6
                height: 6
                radius: 3
                color: area.containsMouse ? Theme.subtext : Theme.dim
            }

            RowLayout {
                id: content
                visible: slot.occupied || slot.active
                anchors.centerIn: parent
                spacing: 4

                Label {
                    text: slot.wsId
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: slot.active ? Theme.accent : Theme.subtext
                }

                Repeater {
                    model: slot.apps
                    delegate: IconImage {
                        required property string modelData
                        implicitSize: 14
                        source: {
                            const e = DesktopEntries.byId(modelData) || DesktopEntries.heuristicLookup(modelData);
                            return Apps.icon(e ? e.icon : modelData);
                        }
                        opacity: slot.active ? 1 : 0.75
                    }
                }
            }

            // the clickable area: the whole height of the bar and the gaps between workspaces too,
            // so they're easy to hit
            MouseArea {
                id: area
                anchors.fill: parent
                anchors.topMargin: -5
                anchors.bottomMargin: -5
                anchors.leftMargin: -1.5
                anchors.rightMargin: -1.5
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Hyprland.dispatch(`hl.dsp.focus({ workspace = ${slot.wsId} })`)
                onDoubleClicked: Hyprland.dispatch(`hl.dsp.focus({ workspace = ${slot.wsId} })`)
            }
        }
    }

    // Scroll (main wheel or the MX Master's thumb wheel) = previous / next workspace. Small steps
    // from smooth / free-spinning wheels add up, so one notch moves one workspace.
    property real wheelAccum: 0
    function scroll(delta) {
        wheelAccum += delta;
        if (Math.abs(wheelAccum) < 100)
            return;
        const step = wheelAccum < 0 ? 1 : -1;
        wheelAccum = 0;
        const current = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1;
        const next = Math.max(1, Math.min(10, current + step));
        if (next !== current)
            Hyprland.dispatch(`hl.dsp.focus({ workspace = ${next} })`);
    }
    Timer { // a pause resets half-done steps
        running: root.wheelAccum !== 0
        interval: 300
        onTriggered: root.wheelAccum = 0
    }
}
