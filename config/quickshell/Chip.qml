import QtQuick
import QtQuick.Layouts

// Choice button in the bar panels: one look everywhere (quick levels, delays, lock times, repeat…).
// Equal widths in a row by default; `selected` (or `chosen`) highlights it.
BarButton {
    id: chip

    property string text: ""
    property string icon: ""
    property bool selected: false
    property alias chosen: chip.selected
    property bool equal: true

    Layout.fillWidth: equal
    Layout.preferredWidth: equal ? 10 : -1
    implicitHeight: 28
    radius: 14
    active: selected
    color: selected ? Qt.alpha(Theme.accent, 0.2) : Qt.rgba(1, 1, 1, 0.06)
    border.width: 1
    border.color: selected ? Qt.alpha(Theme.accent, 0.55) : "transparent"

    Icon { visible: chip.icon !== ""; text: chip.icon; size: 14; color: chip.selected ? Theme.accent : Theme.subtext }
    Label { visible: chip.text !== ""; text: chip.text; font.pixelSize: 11; color: chip.selected ? Theme.accent : Theme.text }
}
