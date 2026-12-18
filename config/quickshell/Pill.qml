import QtQuick
import QtQuick.Layouts

// One rounded "island" of the bar
Rectangle {
    default property alias content: row.data
    property alias spacing: row.spacing
    readonly property real contentWidth: row.implicitWidth
    property bool alignLeft: false // a pill wider than its content: content on the left, not centred

    implicitWidth: row.implicitWidth + 8
    implicitHeight: Theme.barHeight
    radius: Theme.radius
    color: Theme.bg
    border.color: Theme.border
    border.width: 1

    RowLayout {
        id: row
        x: parent.alignLeft ? 4 : (parent.width - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0
    }
}
