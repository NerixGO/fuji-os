import QtQuick

// Material Symbols icon: set `text` to the icon name, e.g. "wifi"
Text {
    property real size: 16
    property bool fill: false

    font.family: Theme.iconFont
    font.pixelSize: size
    font.variableAxes: ({ "FILL": fill ? 1 : 0, "wght": 400, "opsz": 24 })
    color: Theme.text
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
}
