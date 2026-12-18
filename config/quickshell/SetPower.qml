import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Fuji Settings → Power & lock
ColumnLayout {
    id: page
    spacing: 22

    // Lenovo battery conservation mode (charging stops around 80 % to protect the battery)
    readonly property string conservationPath: "/sys/bus/platform/drivers/ideapad_acpi/VPC2004:00/conservation_mode"
    property int conservation: -1 // -1 = not available
    Process {
        id: readConservation
        running: true
        command: ["sh", "-c", "cat /sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode 2>/dev/null || echo -1"]
        stdout: StdioCollector { onStreamFinished: page.conservation = parseInt(this.text.trim()) }
    }
    Process {
        id: writeConservation
        property int value: 0
        // Needs admin rights: a password prompt appears (hyprpolkitagent)
        command: ["pkexec", "sh", "-c", "echo " + value + " > /sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode"]
        onExited: readConservation.running = true
    }

    function minutes(n) {
        return n === 0 ? "Never" : n < 60 ? n + " min" : (n / 60) + " h";
    }

    SSection {
        title: "Battery & power mode"
        hint: "same as the bar's battery panel"
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            BatteryPanel { active: true }
        }
        SSwitch {
            visible: page.conservation >= 0
            icon: "battery_saver"
            title: "Protect battery (stop at ~80 %)"
            subtitle: "Lenovo conservation mode: the battery lasts more years if you're mostly plugged in. Turn off before a trip to charge to 100 %. Asks for your password"
            checked: page.conservation === 1
            onToggled: v => { writeConservation.value = v ? 1 : 0; writeConservation.running = true; }
        }
    }

    SSection {
        title: "Keep awake"
        SSwitch {
            divider: false
            icon: "coffee"
            title: "Don't lock, dim or sleep"
            subtitle: "For movies, long downloads or presentations; turns itself off when you log out"
            checked: Idle.keepAwake
            onToggled: v => Idle.keepAwake = v
        }
    }

    SSection {
        title: "When idle"
        hint: "applied through hypridle"
        SChoice {
            divider: false
            icon: "lock"
            title: "Lock the screen after"
            options: [2, 5, 10, 15, 30, 60, 0].map(n => ({ value: n, label: page.minutes(n) }))
            selected: Idle.lockMin
            onPicked: v => { Idle.lockMin = v; Idle.apply(); }
        }
        SChoice {
            icon: "monitor"
            title: "Turn screens off"
            subtitle: "Minutes after locking"
            options: [1, 2, 5, 10, 0].map(n => ({ value: n, label: page.minutes(n) }))
            selected: Idle.offMin
            onPicked: v => { Idle.offMin = v; Idle.apply(); }
        }
        SChoice {
            icon: "bedtime"
            title: "Sleep after"
            options: [10, 15, 30, 60, 120, 0].map(n => ({ value: n, label: page.minutes(n) }))
            selected: Idle.sleepMin
            onPicked: v => { Idle.sleepMin = v; Idle.apply(); }
        }
        SSwitch {
            visible: Idle.sleepMin > 0
            icon: "power"
            title: "Only sleep on battery"
            subtitle: "Never sleep while plugged in"
            checked: Idle.batteryOnly
            onToggled: v => { Idle.batteryOnly = v; Idle.apply(); }
        }
    }

    SSection {
        title: "Now"
        SRow {
            divider: false
            icon: "lock"
            title: "Lock screen"
            subtitle: "Super+L"
            SButton { text: "Lock"; icon: "lock"; onClicked: Idle.lockNow() }
        }
        SRow {
            icon: "power_settings_new"
            title: "Power"
            SButton { text: "Sleep"; icon: "bedtime"; onClicked: Quickshell.execDetached(["systemctl", "suspend"]) }
            SButton { text: "Restart"; icon: "restart_alt"; onClicked: Quickshell.execDetached(["systemctl", "reboot"]) }
            SButton { text: "Shut down"; icon: "power_settings_new"; danger: true; onClicked: Quickshell.execDetached(["systemctl", "poweroff"]) }
        }
    }
}
