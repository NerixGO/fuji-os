import QtQuick
import QtQuick.Layouts

// Lock & sleep (hypridle): lock now, and three tiles — lock after · screen off · sleep after — each
// showing its value; ‹ › (or the scroll wheel) steps through the choices. In the bar's battery panel.
Rectangle {
    id: root
    Layout.fillWidth: true
    implicitHeight: lockCol.implicitHeight + 24
    radius: 16
    color: Theme.card
    border.color: Theme.cardBorder
    border.width: 1

    function minutes(m) {
        return m === 0 ? "Never" : m >= 60 ? (m / 60) + " h" : m + " min";
    }

    ColumnLayout {
        id: lockCol
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Rectangle {
                implicitWidth: 30
                implicitHeight: 30
                radius: 10
                color: Qt.alpha(Theme.accent, 0.15)
                Icon { anchors.centerIn: parent; text: "lock"; size: 17; color: Theme.accent }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Label { Layout.fillWidth: true; text: "Lock & sleep"; font.pixelSize: 13; font.weight: Font.Bold }
                Label { Layout.fillWidth: true; text: "When you step away"; font.pixelSize: 10; color: Theme.subtext }
            }
            BarButton {
                implicitHeight: 30
                implicitWidth: lockRow.implicitWidth + 24
                radius: 15
                color: Theme.accent
                hoverColor: Qt.lighter(Theme.accent, 1.12)
                onClicked: Idle.lockNow()
                RowLayout {
                    id: lockRow
                    spacing: 5
                    Icon { text: "lock"; size: 15; fill: true; color: Theme.accentText }
                    Label { text: "Lock now"; font.pixelSize: 11; font.weight: Font.Bold; color: Theme.accentText }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            StepTile {
                icon: "lock_clock"
                label: "Lock after"
                options: [5, 10, 15, 30, 0]
                value: Idle.lockMin
                onPicked: v => { Idle.lockMin = v; Idle.apply(); }
            }
            StepTile {
                icon: "monitor"
                label: "Screen off"
                note: Idle.lockMin > 0 ? "after locking" : "needs locking"
                usable: Idle.lockMin > 0
                options: [1, 5, 0]
                value: Idle.offMin
                onPicked: v => { Idle.offMin = v; Idle.apply(); }
            }
            StepTile {
                icon: "bedtime"
                label: "Sleep after"
                options: [30, 60, 0]
                value: Idle.sleepMin
                onPicked: v => { Idle.sleepMin = v; Idle.apply(); }
            }
        }

        RowLayout {
            visible: Idle.sleepMin > 0
            Layout.fillWidth: true
            spacing: 8
            Icon { text: "battery_horiz_050"; size: 16; color: Theme.subtext }
            Label { Layout.fillWidth: true; text: "Only sleep when on battery"; font.pixelSize: 12 }
            Toggle {
                checked: Idle.batteryOnly
                onToggled: { Idle.batteryOnly = !Idle.batteryOnly; Idle.apply(); }
            }
        }
    }

    // A setting as a tile: icon + name, its value big, ‹ › to change it
    component StepTile: Rectangle {
        id: tile
        property string icon
        property string label
        property string note: ""
        property var options: []
        property int value
        property bool usable: true
        signal picked(int v)
        readonly property int at: Math.max(0, options.indexOf(value))
        function step(by) {
            if (!usable)
                return;
            const i = Math.max(0, Math.min(options.length - 1, at + by));
            if (i !== at)
                picked(options[i]);
        }

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 92
        radius: 14
        color: value !== 0 && usable ? Qt.alpha(Theme.accent, 0.1) : Qt.rgba(1, 1, 1, 0.04)
        border.width: 1
        border.color: value !== 0 && usable ? Qt.alpha(Theme.accent, 0.35) : Theme.cardBorder
        opacity: usable ? 1 : 0.45
        Behavior on color { ColorAnimation { duration: 150 } }

        WheelHandler { onWheel: event => tile.step(event.angleDelta.y > 0 ? 1 : -1) }

        ColumnLayout {
            anchors { fill: parent; margins: 10 }
            spacing: 2
            RowLayout {
                Layout.fillWidth: true
                spacing: 5
                Icon { text: tile.icon; size: 15; color: tile.value !== 0 && tile.usable ? Theme.accent : Theme.subtext }
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: tile.label; font.pixelSize: 11; color: Theme.subtext }
            }
            Item { Layout.fillHeight: true }
            RowLayout { // ‹ value ›
                Layout.fillWidth: true
                spacing: 0
                BarButton {
                    implicitWidth: 24
                    implicitHeight: 24
                    radius: 12
                    enabled: tile.usable && tile.at > 0
                    onClicked: tile.step(-1)
                    Icon { text: "chevron_left"; size: 18; color: Theme.text }
                }
                Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: root.minutes(tile.value)
                    font.pixelSize: 16
                    font.weight: Font.Bold
                    color: tile.value !== 0 && tile.usable ? Theme.text : Theme.subtext
                }
                BarButton {
                    implicitWidth: 24
                    implicitHeight: 24
                    radius: 12
                    enabled: tile.usable && tile.at < tile.options.length - 1
                    onClicked: tile.step(1)
                    Icon { text: "chevron_right"; size: 18; color: Theme.text }
                }
            }
            Item { Layout.fillHeight: true }
            Row { // where it is among the choices
                Layout.alignment: Qt.AlignHCenter
                spacing: 4
                Repeater {
                    model: tile.options.length
                    delegate: Rectangle {
                        required property int index
                        width: index === tile.at ? 14 : 5
                        height: 5
                        radius: 2.5
                        color: index === tile.at ? Theme.accent : Qt.rgba(1, 1, 1, 0.18)
                        Behavior on width { NumberAnimation { duration: 150 } }
                    }
                }
            }
            Label {
                visible: tile.note !== ""
                Layout.alignment: Qt.AlignHCenter
                text: tile.note
                font.pixelSize: 9
                color: Theme.subtext
            }
        }
    }
}
