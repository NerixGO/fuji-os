import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets

// Yellow chip while windows are minimized (title bar's yellow button) or hidden by Show Desktop
// (Super+D). Click: list them; click one to bring it back, or restore all.
Pill {
    id: root

    required property var barWindow

    readonly property var hidden: {
        const out = [];
        for (const ws of Hyprland.workspaces.values)
            if (ws.name === "special:minimized" || ws.name === "special:desktop")
                for (const t of ws.toplevels.values)
                    out.push({ t: t, desktop: ws.name === "special:desktop" });
        return out;
    }

    function restore(item) {
        const ws = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1;
        const addr = item.t.address.startsWith("0x") ? item.t.address : "0x" + item.t.address;
        Hyprland.dispatch(`hl.dsp.window.move({ workspace = ${ws}, window = "address:${addr}" })`);
        ShellState.focusWindow(addr);
    }

    visible: hidden.length > 0

    BarButton {
        id: button
        color: Qt.alpha("#febc2e", area.hovered || active ? 0.22 : 0.1)
        active: ShellState.openPanel === "hidden"
        onClicked: ShellState.togglePanel("hidden")

        HoverHandler { id: area }

        // Icons of the hidden apps, overlapping in yellow rings (up to 3), then the count
        Row {
            spacing: -6

            Repeater {
                model: root.hidden.slice(0, 3)
                delegate: Rectangle {
                    id: bubble
                    required property var modelData
                    readonly property string appId: modelData.t.wayland ? modelData.t.wayland.appId : ""
                    width: 20
                    height: 20
                    radius: 10
                    color: Theme.surface
                    border.color: "#febc2e"
                    border.width: 1.5

                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: 13
                        source: {
                            const e = DesktopEntries.byId(bubble.appId) || DesktopEntries.heuristicLookup(bubble.appId);
                            return Apps.icon(e ? e.icon : bubble.appId);
                        }
                    }
                }
            }
        }

        Rectangle {
            implicitWidth: Math.max(18, countLabel.implicitWidth + 8)
            implicitHeight: 18
            radius: 9
            color: "#febc2e"
            Label {
                id: countLabel
                anchors.centerIn: parent
                text: root.hidden.length
                font.pixelSize: 11
                font.weight: Font.Bold
                color: "#3d2a00"
            }
        }

        Dropdown {
            name: "hidden"
            target: button
            barWindow: root.barWindow
            panelWidth: 300

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                PanelHeader {
                    icon: "minimize"
                    title: "Hidden windows"

                    BarButton {
                        implicitHeight: 26
                        color: Qt.alpha("#febc2e", 0.2)
                        onClicked: {
                            for (const item of root.hidden.slice())
                                root.restore(item);
                            ShellState.openPanel = "";
                        }
                        Label { text: "Restore all"; font.pixelSize: 11; color: "#febc2e" }
                    }
                }

                Repeater {
                    model: root.hidden
                    delegate: PanelRow {
                        id: row
                        required property var modelData
                        readonly property string appId: modelData.t.wayland ? modelData.t.wayland.appId : ""
                        title: modelData.t.title
                        subtitle: modelData.desktop ? "Hidden by Show Desktop" : "Minimized"
                        onClicked: {
                            root.restore(modelData);
                            if (root.hidden.length <= 1)
                                ShellState.openPanel = "";
                        }

                        IconImage {
                            implicitSize: 20
                            source: {
                                const e = DesktopEntries.byId(row.appId) || DesktopEntries.heuristicLookup(row.appId);
                                return Apps.icon(e ? e.icon : row.appId);
                            }
                        }
                    }
                }
            }
        }
    }
}
