import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

// Fuji Settings → Bluetooth: the bar's panel (power, scan, connect) plus the adapter and paired
// devices (trust, battery, forget)
ColumnLayout {
    id: page
    spacing: 22

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var paired: Bluetooth.devices.values.filter(d => d.paired || d.bonded)

    SSection {
        title: "Devices nearby"
        hint: "same as the bar's Bluetooth panel"
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            BluetoothPanel { active: true }
        }
    }

    SSection {
        visible: page.adapter !== null
        title: "This computer"
        SRow {
            divider: false
            icon: "badge"
            title: "Name"
            subtitle: "What other devices see when pairing"
            STextBox {
                implicitWidth: 200
                text: page.adapter ? page.adapter.name : ""
                onAccepted: t => { if (page.adapter && t && t !== page.adapter.name) Quickshell.execDetached(["bluetoothctl", "system-alias", t]); }
            }
        }
        SSwitch {
            icon: "visibility"
            title: "Visible to other devices"
            subtitle: "So a phone or headphones can find this computer"
            checked: page.adapter ? page.adapter.discoverable : false
            onToggled: v => { if (page.adapter) page.adapter.discoverable = v; }
        }
    }

    SSection {
        title: "Paired devices"
        hint: page.paired.length ? page.paired.length + " paired" : "none yet"
        Repeater {
            model: page.paired
            SRow {
                id: dev
                required property var modelData
                required property int index
                divider: index > 0
                icon: modelData.icon && modelData.icon.includes("audio") ? "headphones" : modelData.icon && modelData.icon.includes("mouse") ? "mouse"
                    : modelData.icon && modelData.icon.includes("keyboard") ? "keyboard" : modelData.icon && modelData.icon.includes("phone") ? "smartphone" : "bluetooth"
                title: modelData.name || modelData.address
                subtitle: (modelData.connected ? "Connected" : "Not connected")
                    + (modelData.batteryAvailable ? " · battery " + Math.round(modelData.battery * 100) + " %" : "")
                    + " · " + modelData.address
                Label { text: "Trusted"; font.pixelSize: 11; color: Theme.subtext }
                Toggle { checked: dev.modelData.trusted; onToggled: dev.modelData.trusted = !dev.modelData.trusted }
                SButton {
                    text: dev.modelData.connected ? "Disconnect" : "Connect"
                    onClicked: dev.modelData.connected ? dev.modelData.disconnect() : dev.modelData.connect()
                }
                SButton { danger: true; icon: "delete"; onClicked: dev.modelData.forget() }
            }
        }
    }
}
