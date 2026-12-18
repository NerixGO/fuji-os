import QtQuick

// Fuji Settings: row with an on/off switch
SRow {
    id: sw
    property bool checked: false
    signal toggled(bool value)
    Toggle { checked: sw.checked; onToggled: sw.toggled(!sw.checked) }
}
