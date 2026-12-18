import QtQuick
import Quickshell
import Quickshell.Hyprland

// Put inside a layer window (menu, Spotlight, picker…): while `on`, it holds a Hyprland focus grab,
// so windows under it can't be grabbed by their (invisible) borders or title bars through it.
// A click outside the grabbed windows emits outsideClick.
Item {
    id: g
    property bool on: false
    property var windows: []
    signal outsideClick

    HyprlandFocusGrab {
        id: grab
        windows: g.windows
        onCleared: if (g.on) g.outsideClick()
    }
    Timer { // started right away, the grab ended at once
        id: later
        interval: 60
        onTriggered: grab.active = g.on
    }
    onOnChanged: {
        if (on)
            later.restart();
        else
            grab.active = false;
    }
}
