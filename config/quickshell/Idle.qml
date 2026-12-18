pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Lock & sleep settings (applied through scripts/idle.sh → hypridle)
Singleton {
    id: root

    property int lockMin: 10
    property int offMin: 1
    property int sleepMin: 30
    property bool batteryOnly: true

    // Keep awake: no lock, screen-off or sleep while on, not even when the lid closes
    // (hypridle and logind honor this systemd inhibitor)
    property bool keepAwake: false
    Process {
        running: root.keepAwake
        command: ["systemd-inhibit", "--what=idle:sleep:handle-lid-switch", "--who=Fuji", "--why=Keep awake (Fuji Settings)", "sleep", "infinity"]
    }

    function apply() {
        stateFile.setText(JSON.stringify({ lockMin: lockMin, offMin: offMin, sleepMin: sleepMin, batteryOnly: batteryOnly }) + "\n");
        Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/quickshell/scripts/idle.sh",
            String(lockMin), String(offMin), String(sleepMin), batteryOnly ? "1" : "0"]);
    }

    function lockNow() {
        ShellState.openPanel = "";
        Quickshell.execDetached(["loginctl", "lock-session"]);
    }

    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.config/quickshell/idle.json"
        onLoaded: {
            try {
                const s = JSON.parse(text());
                root.lockMin = s.lockMin;
                root.offMin = s.offMin;
                root.sleepMin = s.sleepMin;
                root.batteryOnly = s.batteryOnly;
            } catch (e) {}
        }
    }
}
