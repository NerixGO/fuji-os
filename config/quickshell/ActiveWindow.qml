import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets

// App icon + title of the focused window. Short on space: the title shrinks, then only the icon
// shows, and the pill hides when even that doesn't fit.
Pill {
    id: root

    property real maxWidth: 360
    readonly property var toplevel: Hyprland.activeToplevel
    readonly property string appId: toplevel && toplevel.wayland ? toplevel.wayland.appId : ""
    readonly property var entry: appId !== "" ? (DesktopEntries.byId(appId) || DesktopEntries.heuristicLookup(appId)) : null

    readonly property bool iconOnly: maxWidth < 130
    property bool fill: false // as wide as maxWidth (not just the title's length)
    implicitWidth: fill && !iconOnly ? maxWidth : contentWidth + 8
    alignLeft: fill
    visible: Settings.bar.windowTitle && toplevel !== null && toplevel.title !== "" && maxWidth >= 36
    spacing: 8

    Item { implicitWidth: 3; visible: !root.iconOnly }

    IconImage {
        implicitSize: 16
        visible: root.appId !== ""
        source: Apps.icon(root.entry ? root.entry.icon : root.appId)
    }

    ColumnLayout {
        spacing: -2
        Layout.maximumWidth: Math.max(0, root.maxWidth - 50)

        Label {
            visible: !root.iconOnly
            Layout.fillWidth: true
            Layout.maximumWidth: Math.max(0, root.maxWidth - 50)
            elide: Text.ElideRight
            text: root.toplevel ? root.toplevel.title : ""
        }
    }

    Item { implicitWidth: 3 }
}
