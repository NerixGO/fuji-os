pragma Singleton

import QtQuick
import Quickshell

// Shared colors, fonts and sizes for the bar, launcher and panels
Singleton {
    readonly property color bg: Qt.rgba(0.078, 0.078, 0.118, Settings.theme.barOpacity) // bar islands: glass (blurred by Hyprland)
    readonly property color surface: Qt.rgba(0.102, 0.102, 0.157, Settings.theme.panelOpacity) // panels: barely translucent over the blur
    readonly property color surface2: "#232336" // cards inside panels
    // Bar panels: one look for every card and choice button (Card / HeroCard / Chip)
    readonly property color card: Qt.rgba(1, 1, 1, 0.05)
    readonly property color cardBorder: Qt.rgba(1, 1, 1, 0.07)
    readonly property int cardRadius: 14
    readonly property color hover: "#18ffffff"
    readonly property color border: "#1affffff"
    readonly property color text: "#cdd6f4"
    readonly property color subtext: "#7f849c"
    readonly property color dim: "#45475a"
    readonly property color accent: Settings.theme.accent   // Fuji Settings → Appearance
    readonly property color accent2: Settings.theme.accent2
    readonly property color red: "#ff5f57"
    readonly property color yellow: "#f9e2af"
    readonly property color accentText: "#11111b"

    readonly property string font: Settings.theme.font
    readonly property string iconFont: "Material Symbols Rounded"

    readonly property int barHeight: 34
    readonly property int barTop: 6     // gap above the bar
    readonly property int barMargin: 10 // gap left/right of the bar
    readonly property int radius: Settings.theme.radius
    readonly property int panelWidth: 320
}
