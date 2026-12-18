import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower

// Battery: charge + live stats, power mode, connected devices' batteries; in the bar also lock & sleep
ColumnLayout {
    id: root

    property bool active: false
    property bool withDisplays: false

    readonly property var battery: UPower.displayDevice
    readonly property var cell: UPower.devices.values.find(d => d.isLaptopBattery) || null // the real battery (health)
    readonly property real percent: battery ? (battery.percentage > 1 ? battery.percentage : battery.percentage * 100) : 0
    readonly property bool charging: battery !== null && (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.PendingCharge)
    readonly property bool full: battery !== null && battery.state === UPowerDeviceState.FullyCharged
    readonly property bool onBattery: battery !== null && battery.state === UPowerDeviceState.Discharging
    readonly property color level: charging || full ? Theme.accent2 : percent <= 15 ? Theme.red : percent <= 30 ? Theme.yellow : Theme.accent

    function duration(seconds) {
        const h = Math.floor(seconds / 3600);
        const m = Math.round((seconds % 3600) / 60);
        return h > 0 ? h + " h " + m + " min" : m + " min";
    }

    Layout.fillWidth: true
    spacing: 14

    // ================= Header =================
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Rectangle {
            implicitWidth: 36
            implicitHeight: 36
            radius: 12
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(root.level, 0.4) }
                GradientStop { position: 1; color: Qt.alpha(root.level, 0.15) }
            }
            Icon { anchors.centerIn: parent; text: root.charging ? "battery_charging_full" : "battery_full"; rotation: 90; size: 19; fill: true; color: Theme.text }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label { Layout.fillWidth: true; text: "Battery"; font.pixelSize: 16; font.weight: Font.Bold }
            Label {
                text: root.onBattery ? "Running on battery" : "Plugged in"
                font.pixelSize: 11
                color: Theme.subtext
            }
        }
        Rectangle { // power source
            implicitWidth: srcRow.implicitWidth + 20
            implicitHeight: 28
            radius: 14
            color: Qt.alpha(root.onBattery ? Theme.text : Theme.accent2, 0.1)
            RowLayout {
                id: srcRow
                anchors.centerIn: parent
                spacing: 5
                Icon { text: root.onBattery ? "battery_horiz_075" : "power"; size: 15; color: root.onBattery ? Theme.subtext : Theme.accent2 }
                Label { text: root.onBattery ? "Battery" : "AC power"; font.pixelSize: 11; font.weight: Font.DemiBold; color: root.onBattery ? Theme.subtext : Theme.accent2 }
            }
        }        BarButton { // lock & sleep timings: Fuji Settings → Power & lock
            implicitWidth: 28
            implicitHeight: 28
            radius: 14
            color: Qt.rgba(1, 1, 1, 0.06)
            hoverColor: Qt.rgba(1, 1, 1, 0.12)
            onClicked: {
                ShellState.openPanel = "";
                Quickshell.execDetached(["qs", "ipc", "call", "settings", "open", "power"]);
            }
            Icon { text: "settings"; size: 15; color: Theme.subtext }
        }
    }

    // ================= Charge =================
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 118
        radius: 18
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(root.level, 0.18) }
            GradientStop { position: 1; color: Qt.alpha(root.level, 0.04) }
        }
        border.width: 1
        border.color: Qt.alpha(root.level, 0.35)

        RowLayout {
            anchors { fill: parent; leftMargin: 18; rightMargin: 16 }
            spacing: 18

            Item { // the battery, filled to the level
                implicitWidth: 92
                implicitHeight: 48
                Rectangle {
                    id: shell
                    width: 86
                    height: 48
                    radius: 12
                    color: Qt.rgba(0, 0, 0, 0.18)
                    border.width: 2
                    border.color: Qt.alpha(root.level, 0.75)
                    Rectangle {
                        x: 5
                        y: 5
                        height: parent.height - 10
                        width: Math.max(6, (parent.width - 10) * Math.min(1, root.percent / 100))
                        radius: 7
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Qt.alpha(root.level, 0.7) }
                            GradientStop { position: 1; color: root.level }
                        }
                        Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
                    }
                    Icon {
                        anchors.centerIn: parent
                        visible: root.charging
                        text: "bolt"
                        fill: true
                        size: 24
                        color: "white"
                        style: Text.Outline
                        styleColor: Qt.rgba(0, 0, 0, 0.35)
                        SequentialAnimation on opacity {
                            running: root.charging
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.55; duration: 900; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: 900; easing.type: Easing.InOutSine }
                        }
                    }
                }
                Rectangle { // terminal
                    anchors { left: shell.right; leftMargin: 2; verticalCenter: shell.verticalCenter }
                    width: 5
                    height: 18
                    radius: 2.5
                    color: Qt.alpha(root.level, 0.75)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Label {
                    text: Math.round(root.percent) + "%"
                    font.pixelSize: 36
                    font.weight: Font.Bold
                    color: root.level
                }
                Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    text: {
                        if (!root.battery)
                            return "";
                        if (root.full)
                            return "Fully charged";
                        if (root.charging)
                            return root.battery.timeToFull > 0 ? root.duration(root.battery.timeToFull) + " until full" : "Charging";
                        if (!root.onBattery)
                            return "Not charging";
                        return root.battery.timeToEmpty > 0 ? root.duration(root.battery.timeToEmpty) + " left" : "On battery";
                    }
                }
            }

            // Live numbers
            ColumnLayout {
                spacing: 6
                Stat {
                    visible: root.battery !== null && Math.abs(root.battery.changeRate || 0) > 0.05
                    icon: root.charging ? "bolt" : "electric_meter"
                    label: root.charging ? "Charging at" : "Using"
                    value: root.battery ? Math.abs(root.battery.changeRate).toFixed(1) + " W" : ""
                }
                Stat {
                    visible: root.cell !== null && root.cell.healthSupported === true && root.cell.healthPercentage > 0
                    icon: "favorite"
                    label: "Health"
                    value: root.cell ? Math.round(root.cell.healthPercentage) + "%" : ""
                }
                Stat {
                    visible: root.battery !== null && root.battery.energyCapacity > 0
                    icon: "battery_profile"
                    label: "Energy"
                    value: root.battery ? root.battery.energy.toFixed(0) + " / " + root.battery.energyCapacity.toFixed(0) + " Wh" : ""
                }
            }
        }
    }

    // ================= Power mode =================
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Repeater {
            model: [
                { profile: PowerProfile.PowerSaver, icon: "eco", label: "Saver", about: "Longer battery", tint: "#a6e3a1" },
                { profile: PowerProfile.Balanced, icon: "balance", label: "Balanced", about: "The default", tint: "#f9e2af" },
                { profile: PowerProfile.Performance, icon: "rocket_launch", label: "Performance", about: "Fastest", tint: "#f38ba8" }
            ]
            delegate: Rectangle {
                id: mode
                required property var modelData
                readonly property bool chosen: PowerProfiles.profile === modelData.profile
                readonly property color tint: modelData.tint
                visible: modelData.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 64
                radius: 14
                color: chosen ? Qt.alpha(tint, 0.14) : modeArea.containsMouse ? Theme.hover : Theme.card
                border.width: 1
                border.color: chosen ? Qt.alpha(tint, 0.6) : Theme.cardBorder
                Behavior on color { ColorAnimation { duration: 120 } }
                MouseArea { id: modeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: PowerProfiles.profile = mode.modelData.profile }
                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
                    spacing: 9
                    Rectangle {
                        implicitWidth: 30
                        implicitHeight: 30
                        radius: 10
                        color: Qt.alpha(mode.tint, mode.chosen ? 0.25 : 0.1)
                        Icon { anchors.centerIn: parent; text: mode.modelData.icon; size: 17; fill: mode.chosen; color: mode.tint }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Label { Layout.fillWidth: true; elide: Text.ElideRight; text: mode.modelData.label; font.pixelSize: 12; font.weight: Font.Bold; color: mode.chosen ? mode.tint : Theme.text }
                        Label { Layout.fillWidth: true; elide: Text.ElideRight; text: mode.modelData.about; font.pixelSize: 10; color: Theme.subtext }
                    }
                }
            }
        }
    }

    // ================= Stay awake, then accessories (slim full-width rows) =================
    // Stay awake: no lock, screen-off or sleep, not even with the lid closed (systemd inhibitor).
    // The lock / sleep timings: the ⚙ in the header (Fuji Settings → Power & lock).
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            implicitHeight: 56
            radius: 14
            color: Idle.keepAwake ? Qt.alpha(Theme.yellow, 0.12) : awakeArea.containsMouse ? Theme.hover : Theme.card
            border.width: 1
            border.color: Idle.keepAwake ? Qt.alpha(Theme.yellow, 0.5) : Theme.cardBorder
            Behavior on color { ColorAnimation { duration: 150 } }
            MouseArea { id: awakeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Idle.keepAwake = !Idle.keepAwake }
            RowLayout {
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                spacing: 10
                Rectangle {
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: 10
                    color: Idle.keepAwake ? Qt.alpha(Theme.yellow, 0.22) : Qt.rgba(1, 1, 1, 0.06)
                    Icon { anchors.centerIn: parent; text: "coffee"; size: 18; fill: Idle.keepAwake; color: Idle.keepAwake ? Theme.yellow : Theme.text }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Label { Layout.fillWidth: true; text: "Stay awake"; font.pixelSize: 12; font.weight: Font.Bold; color: Idle.keepAwake ? Theme.yellow : Theme.text }
                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: Idle.keepAwake ? "No lock or sleep, even with the lid closed" : "No lock or sleep while it's on"
                        font.pixelSize: 10
                        color: Theme.subtext
                    }
                }
                Toggle { checked: Idle.keepAwake; onToggled: Idle.keepAwake = !Idle.keepAwake }
            }
        }

        RowLayout { // section: accessories' batteries
            visible: Peripherals.devices.length > 0
            Layout.fillWidth: true
            Layout.topMargin: 6
            spacing: 8
            Icon { text: "devices_other"; size: 15; color: Theme.subtext }
            Label { text: "ACCESSORIES"; font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1.2; color: Theme.subtext }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }
            Label { text: Peripherals.devices.length + (Peripherals.devices.length === 1 ? " device" : " devices"); font.pixelSize: 10; color: Theme.subtext }
        }

        Repeater { // keyboard, mouse, headphones…
            model: Peripherals.devices
            delegate: Rectangle {
                id: dev
                required property var modelData
                readonly property real pct: Peripherals.percent(modelData)
                readonly property bool devCharging: Peripherals.charging(modelData)
                readonly property color tint: devCharging ? Theme.accent2 : pct <= 15 ? Theme.red : pct <= 30 ? Theme.yellow : Theme.accent
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 56
                radius: 14
                color: Theme.card
                border.width: 1
                border.color: Theme.cardBorder
                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 14 }
                    spacing: 10
                    Rectangle {
                        implicitWidth: 32
                        implicitHeight: 32
                        radius: 10
                        color: Qt.alpha(dev.tint, 0.15)
                        Icon { anchors.centerIn: parent; text: Peripherals.icon(dev.modelData); size: 18; fill: true; color: dev.tint }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: Peripherals.name(dev.modelData); font.pixelSize: 12; font.weight: Font.Bold }
                            Icon { visible: dev.devCharging; text: "bolt"; size: 12; fill: true; color: Theme.accent2 }
                            Label { text: Math.round(dev.pct) + "%"; font.pixelSize: 12; font.weight: Font.Bold; color: dev.tint }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 4
                            radius: 2
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Rectangle {
                                width: parent.width * Math.min(1, dev.pct / 100)
                                height: parent.height
                                radius: 2
                                color: dev.tint
                            }
                        }
                    }
                }
            }
        }
    }

    // small "label · value" line in the charge card
    component Stat: RowLayout {
        id: st
        property string icon
        property string label
        property string value
        Layout.alignment: Qt.AlignRight
        spacing: 6
        Icon { text: st.icon; size: 14; color: Theme.subtext }
        Label { text: st.label; font.pixelSize: 11; color: Theme.subtext }
        Label { text: st.value; font.pixelSize: 12; font.weight: Font.Bold }
    }
}
