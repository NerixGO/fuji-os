import QtQuick

// Fuji Settings: row of choice chips
SRow {
    id: ch
    property var options: [] // [{ value, label }]
    property var selected
    signal picked(var value)
    Repeater {
        model: ch.options
        SChip {
            required property var modelData
            text: modelData.label
            active: JSON.stringify(ch.selected) === JSON.stringify(modelData.value)
            onClicked: ch.picked(modelData.value)
        }
    }
}
