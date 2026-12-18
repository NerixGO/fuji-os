import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

// Bluetooth: on / off, then your devices in three groups: connected (battery, disconnect), paired
// (click to connect, forget), nearby (click to pair). Scans while the panel is open.
ColumnLayout {
    id: root

    property bool active: false // panel open: scan for devices

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter !== null && adapter.enabled
    readonly property var all: adapter ? adapter.devices.values.filter(d => d.name && d.name !== d.address) : []
    readonly property var connected: all.filter(d => d.connected)
    readonly property var paired: all.filter(d => d.paired && !d.connected).sort((a, b) => a.name.localeCompare(b.name))
    readonly property var nearby: all.filter(d => !d.paired && !d.connected).sort((a, b) => a.name.localeCompare(b.name))

    function deviceIcon(d) {
        const i = d.icon || "";
        if (i.includes("headset") || i.includes("headphone"))
            return "headphones";
        if (i.includes("mouse"))
            return "mouse";
        if (i.includes("keyboard"))
            return "keyboard";
        if (i.includes("phone"))
            return "smartphone";
        if (i.includes("gaming"))
            return "sports_esports";
        if (i.includes("audio") || i.includes("speaker"))
            return "speaker";
        if (i.includes("computer"))
            return "computer";
        return "bluetooth";
    }
    function batteryOf(d) {
        return d.batteryAvailable ? Math.round(d.battery > 1 ? d.battery : d.battery * 100) : -1;
    }
    function busyText(d) {
        if (d.state === BluetoothDeviceState.Connecting)
            return "Connecting…";
        if (d.state === BluetoothDeviceState.Disconnecting)
            return "Disconnecting…";
        if (d.pairing)
            return "Pairing…";
        return "";
    }
    // The radio is often rfkill-blocked (KDE, airplane mode): lift the block first, then power on
    function setPower(on) {
        if (on) {
            Quickshell.execDetached(["rfkill", "unblock", "bluetooth"]);
            powerOn.restart();
        } else {
            adapter.enabled = false;
            Quickshell.execDetached(["rfkill", "block", "bluetooth"]);
        }
    }
    Timer { // the radio needs a moment after unblocking (Lenovo: the chip resets): keep trying ~5 s
        id: powerOn
        interval: 500
        repeat: true
        property int tries: 0
        onRunningChanged: if (running) tries = 0
        onTriggered: {
            if (root.adapter && root.adapter.enabled || ++tries > 10) {
                stop();
                return;
            }
            if (root.adapter)
                root.adapter.enabled = true;
        }
    }

    Layout.fillWidth: true
    spacing: 12

    Binding {
        target: root.adapter
        property: "discovering"
        value: root.active && root.on
        when: root.adapter !== null
    }

    // ================= Header =================
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Rectangle {
            implicitWidth: 36
            implicitHeight: 36
            radius: 12
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.accent, root.on ? 0.4 : 0.15) }
                GradientStop { position: 1; color: Qt.alpha(Theme.accent2, root.on ? 0.15 : 0.05) }
            }
            Icon { anchors.centerIn: parent; text: !root.on ? "bluetooth_disabled" : root.connected.length ? "bluetooth_connected" : "bluetooth"; size: 19; fill: true; color: Theme.text }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label { Layout.fillWidth: true; text: "Bluetooth"; font.pixelSize: 16; font.weight: Font.Bold }
            Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: !root.adapter ? "No Bluetooth adapter" : !root.on ? "Off" : root.connected.length ? root.connected.length + " connected" : "On  ·  nothing connected"
                font.pixelSize: 11
                color: Theme.subtext
            }
        }
        Toggle {
            visible: root.adapter !== null
            checked: root.on
            onToggled: root.setPower(!root.on)
        }
    }

    // ================= Connected =================
    Group {
        visible: root.on && root.connected.length > 0
        title: "Connected"
        icon: "link"
        Repeater {
            model: root.connected
            delegate: DeviceRow { required property var modelData; device: modelData }
        }
    }

    // ================= Paired =================
    Group {
        visible: root.on && root.paired.length > 0
        title: "My devices"
        icon: "devices"
        Repeater {
            model: root.paired
            delegate: DeviceRow { required property var modelData; device: modelData }
        }
    }

    // ================= Nearby =================
    Group {
        visible: root.on
        title: "Nearby"
        icon: "bluetooth_searching"
        note: root.adapter && root.adapter.discovering ? "Searching…" : ""
        Repeater {
            model: root.nearby
            delegate: DeviceRow { required property var modelData; device: modelData }
        }
        Label {
            visible: root.nearby.length === 0
            Layout.leftMargin: 4
            text: "Put a device in pairing mode to see it here"
            font.pixelSize: 11
            color: Theme.subtext
        }
    }

    // ================= Off =================
    RowLayout {
        visible: root.adapter !== null && !root.on
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 10
        Icon { text: "bluetooth_disabled"; size: 18; color: Theme.subtext }
        Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: "Bluetooth is off. Turn it on to connect headphones, mice, keyboards…"; font.pixelSize: 12; color: Theme.subtext }
    }

    // ================= Pieces =================

    // A group: hairline, small heading (icon · title · note), its rows
    component Group: ColumnLayout {
        id: grp
        property string title
        property string icon
        property string note: ""
        default property alias rows: grpRows.data
        Layout.fillWidth: true
        spacing: 6
        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 8
            Icon { text: grp.icon; size: 15; color: Theme.subtext }
            Label { Layout.fillWidth: true; text: grp.title; font.pixelSize: 12; font.weight: Font.DemiBold }
            Label { visible: grp.note !== ""; text: grp.note; font.pixelSize: 11; color: Theme.subtext }
        }
        ColumnLayout { id: grpRows; Layout.fillWidth: true; spacing: 2 }
    }

    // One device: round icon, name, what it's doing (or its battery), the action on the right.
    // Click: connected → nothing (use Disconnect), paired → connect, nearby → pair, then connect.
    component DeviceRow: Rectangle {
        id: dr
        property var device
        property bool connectAfterPair: false
        readonly property int battery: root.batteryOf(device)
        readonly property string busy: root.busyText(device)
        Layout.fillWidth: true
        implicitHeight: 48
        radius: 12
        color: drHover.hovered && !device.connected ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
        HoverHandler { id: drHover }
        MouseArea {
            anchors.fill: parent
            cursorShape: dr.device.connected ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: {
                if (dr.device.connected)
                    return;
                if (dr.device.paired) {
                    dr.device.connect();
                } else {
                    dr.connectAfterPair = true;
                    dr.device.pair();
                }
            }
        }
        Connections {
            target: dr.device
            function onPairedChanged() {
                if (dr.device.paired && dr.connectAfterPair) {
                    dr.connectAfterPair = false;
                    dr.device.trusted = true;
                    dr.device.connect();
                }
            }
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 4; rightMargin: 6 }
            spacing: 10
            Rectangle {
                implicitWidth: 36
                implicitHeight: 36
                radius: 18
                color: dr.device.connected ? Qt.alpha(Theme.accent, 0.22) : Qt.rgba(1, 1, 1, 0.07)
                Icon { anchors.centerIn: parent; text: root.deviceIcon(dr.device); size: 18; fill: dr.device.connected; color: dr.device.connected ? Theme.accent : Theme.text }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: dr.device.name; font.pixelSize: 12; font.weight: dr.device.connected ? Font.DemiBold : Font.Normal }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    visible: dr.busy !== "" || dr.battery >= 0 || !dr.device.paired
                    Label {
                        visible: dr.busy !== "" || (dr.battery < 0 && !dr.device.paired)
                        text: dr.busy !== "" ? dr.busy : "New · click to pair"
                        font.pixelSize: 10
                        color: dr.busy !== "" ? Theme.accent : Theme.subtext
                    }
                    Rectangle { // battery
                        visible: dr.busy === "" && dr.battery >= 0
                        implicitWidth: 44
                        implicitHeight: 4
                        radius: 2
                        color: Qt.rgba(1, 1, 1, 0.1)
                        Rectangle {
                            width: parent.width * dr.battery / 100
                            height: parent.height
                            radius: 2
                            color: dr.battery <= 15 ? Theme.red : dr.battery <= 30 ? Theme.yellow : Theme.accent
                        }
                    }
                    Label { visible: dr.busy === "" && dr.battery >= 0; text: dr.battery + "%"; font.pixelSize: 10; color: Theme.subtext }
                }
            }
            // actions
            BarButton {
                visible: dr.device.connected && dr.busy === ""
                implicitHeight: 26
                implicitWidth: dcLabel.implicitWidth + 20
                radius: 13
                color: Qt.rgba(1, 1, 1, 0.06)
                hoverColor: Qt.alpha(Theme.red, 0.22)
                opacity: drHover.hovered ? 1 : 0.55
                onClicked: dr.device.disconnect()
                Label { id: dcLabel; text: "Disconnect"; font.pixelSize: 10 }
            }
            SafeForget {
                visible: dr.device.paired && !dr.device.connected && dr.busy === "" && (drHover.hovered || asking)
                onConfirmed: dr.device.forget()
            }
            Icon {
                visible: dr.busy !== ""
                text: "progress_activity"
                size: 16
                color: Theme.accent
                RotationAnimation on rotation { running: dr.busy !== ""; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
            }
        }
    }

    // Forget, made hard to hit by accident: a tiny trash icon; the first click asks "Forget?",
    // only a second click forgets (it goes back after 3 s)
    component SafeForget: BarButton {
        id: sf
        property bool asking: false
        signal confirmed
        implicitHeight: 24
        implicitWidth: asking ? sfRow.implicitWidth + 18 : 24
        radius: 12
        color: asking ? Qt.alpha(Theme.red, 0.22) : "transparent"
        hoverColor: asking ? Qt.alpha(Theme.red, 0.32) : Qt.rgba(1, 1, 1, 0.08)
        onClicked: {
            if (asking) {
                asking = false;
                sf.confirmed();
            } else {
                asking = true;
                sfTimer.restart();
            }
        }
        onVisibleChanged: if (!visible) asking = false
        Timer { id: sfTimer; interval: 3000; onTriggered: sf.asking = false }
        RowLayout {
            id: sfRow
            spacing: 4
            Icon { text: "delete"; size: 13; color: sf.asking ? Theme.red : Theme.subtext }
            Label { visible: sf.asking; text: "Forget?"; font.pixelSize: 10; font.weight: Font.Bold; color: Theme.red }
        }
    }
}
