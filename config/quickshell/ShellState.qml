pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
    // Pushed in from hyprland.lua via `qs ipc call modes setFloat <bool>` (Super+Shift+T)
    property bool floatMode: false
    property bool maxMode: false // Super+Shift+Backspace

    // Name of the open bar panel ("" = none) and the screen it's on; only one is open at a time
    property string openPanel: ""
    property string openScreen: ""

    // After a panel / menu opens or closes: make Hyprland re-check what's under the (unmoved)
    // pointer, so spam-clicking the bar works without wiggling the mouse (hyprland.lua refreshPointer)
    function refreshPointer() {
        pointerTimer.restart();
    }

    property Timer pointerTimer: Timer {
        interval: 40
        onTriggered: Quickshell.execDetached(["hyprctl", "eval", "refreshPointer()"])
    }

    // Right-click menu (ContextMenu.qml): which screen it's on ("" = closed) and where
    property string menuScreen: ""
    property point menuPos: Qt.point(0, 0)

    function showMenu(screenName, x, y) {
        openPanel = "";
        menuPos = Qt.point(x, y);
        menuScreen = screenName;
    }

    // Focus a window and raise it: focusing alone leaves a floating window buried under others.
    // `address` may be a Hyprland address with or without "0x".
    function focusWindow(address) {
        const addr = address.startsWith("0x") ? address : "0x" + address;
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${addr}" })`);
        Hyprland.dispatch(`hl.dsp.window.alter_zorder({ mode = "top", window = "address:${addr}" })`);
    }

    // Ask the chat window (ChatWindow.qml) to open / come to the front
    signal chatRequested

    function openChat() {
        openPanel = "";
        chatRequested();
    }

    function togglePanel(name) {
        const screen = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        if (openPanel === name && openScreen === screen) {
            openPanel = "";
        } else {
            openPanel = name;
            openScreen = screen;
        }
    }
}
