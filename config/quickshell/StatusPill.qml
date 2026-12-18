import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Networking
import Quickshell.Bluetooth

// The shy bar: status icons that hop out when the cursor reaches the bar. Their order, which ones
// show and where the dividers go come from Fuji Settings → Top bar → Shy bar (Settings.bar.shy /
// shyHidden). Each icon opens its own panel.
Pill {
    id: root

    required property var barWindow
    property bool compact: false
    property bool revealed: true // Bar.qml: slid out (hover) or not

    readonly property var defaultOrder: ["mic", "capture", "agent", "|", "network", "bluetooth", "|", "sound", "display", "battery", "|", "bell"]
    readonly property var parts: ({ mic: cMic, capture: cCapture, agent: cAgent, network: cNet, bluetooth: cBt, sound: cSound, display: cDisplay, battery: cBattery, bell: cBell })
    // What's shown, in order; dividers only between icons (never doubled or at the ends)
    readonly property var shown: {
        const hidden = Settings.bar.shyHidden || [];
        const saved = (Settings.bar.shy && Settings.bar.shy.length ? Settings.bar.shy : defaultOrder).filter(id => id === "|" || parts[id] !== undefined);
        for (const id of Object.keys(parts)) // icons added in a later version: at the end
            if (saved.indexOf(id) < 0)
                saved.push(id);
        const out = [];
        for (const id of saved) {
            if (id === "|") {
                if (out.length && out[out.length - 1] !== "|")
                    out.push(id);
            } else if (hidden.indexOf(id) < 0) {
                out.push(id);
            }
        }
        while (out.length && out[out.length - 1] === "|")
            out.pop();
        return out;
    }

    Repeater {
        model: root.shown
        delegate: Loader {
            required property string modelData
            required property int index
            readonly property int slot: root.shown.length - 1 - index // hop-out order: from the right
            sourceComponent: modelData === "|" ? cDivider : root.parts[modelData]
            // icons that only make sense sometimes (no Bluetooth adapter, no battery…)
            visible: modelData === "agent" ? Settings.bar.agent : modelData === "bluetooth" ? root.adapter !== null : modelData === "battery" ? root.hasBattery : true
        }
    }

    Component {
        id: cDivider
        Item {
            implicitWidth: 7
            implicitHeight: 14
            Rectangle {
                anchors.centerIn: parent
                width: 1
                height: 14
                color: Qt.alpha(Theme.text, 0.22)
                opacity: root.revealed ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }
        }
    }

    // ---- Dictation mic and capture camera, both alike: click = the panel (or stop while
    // dictating / recording), right click = the quick action (dictate / area screenshot) ----
    Component {
        id: cMic
        BarButton {
            revealIndex: parent && parent.slot !== undefined ? parent.slot : 0
            revealed: root.revealed
            id: micButton
            active: ShellState.openPanel === "dictation"
            color: Dictation.phase === "listening" ? Qt.alpha(Theme.red, 0.2) : active ? Qt.alpha(Theme.accent, 0.18) : "transparent"
            // Same as the camera: click = its panel (or stop while listening), right click = the quick action
            onClicked: mouse => {
                if (Dictation.phase === "listening" || mouse.button === Qt.RightButton)
                    Dictation.toggle();
                else
                    ShellState.togglePanel("dictation");
            }

            Icon {
                text: Dictation.phase === "transcribing" ? "graphic_eq" : "mic"
                fill: Dictation.phase === "listening"
                color: Dictation.phase === "listening" ? Theme.red : Dictation.phase === "transcribing" ? Theme.accent : Theme.text
            }

            Dropdown {
                name: "dictation"
                target: micButton
                barWindow: root.barWindow
                panelWidth: 330
                DictationPanel { active: ShellState.openPanel === "dictation" }
            }
        }
    }

    Component {
        id: cCapture
        BarButton {
            revealIndex: parent && parent.slot !== undefined ? parent.slot : 0
            revealed: root.revealed
            id: captureButton
            active: ShellState.openPanel === "capture"
            color: Capture.recording ? (Capture.paused ? Qt.alpha(Theme.yellow, 0.2) : Qt.alpha(Theme.red, 0.22)) : active ? Qt.alpha(Theme.accent, 0.18) : "transparent"
            border.width: Capture.recording ? 1 : 0
            border.color: Capture.paused ? Qt.alpha(Theme.yellow, 0.6) : Qt.alpha(Theme.red, 0.6)
            // While recording: click = finish and save, right click = pause / resume.
            // Otherwise: click = the capture panel, right click = screenshot of the screen right away.
            onClicked: mouse => {
                if (Capture.recording)
                    mouse.button === Qt.RightButton ? Capture.togglePause() : Capture.toggleRecording();
                else if (mouse.button === Qt.RightButton)
                    Capture.quickShot("screen");
                else
                    ShellState.togglePanel("capture");
            }

            Rectangle { // recording: blinking red dot
                visible: Capture.recording && !Capture.paused
                implicitWidth: 9
                implicitHeight: 9
                radius: 4.5
                color: Theme.red
                SequentialAnimation on opacity {
                    running: Capture.recording && !Capture.paused
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.3; duration: 700 }
                    NumberAnimation { to: 1; duration: 700 }
                }
            }
            Icon { // paused
                visible: Capture.recording && Capture.paused
                text: "pause"
                fill: true
                size: 15
                color: Theme.yellow
            }
            Label {
                visible: Capture.recording
                text: Math.floor(Capture.recSeconds / 60) + ":" + String(Capture.recSeconds % 60).padStart(2, "0")
                color: Capture.paused ? Theme.yellow : Theme.red
                font.weight: Font.DemiBold
            }
            // Saving (after stop): spinner until the file is written
            Icon {
                visible: Capture.saving
                text: "progress_activity"
                color: Theme.accent
                RotationAnimation on rotation {
                    running: Capture.saving
                    from: 0
                    to: 360
                    duration: 900
                    loops: Animation.Infinite
                }
            }
            Icon {
                visible: !Capture.recording && !Capture.saving
                text: "photo_camera"
            }

            Dropdown {
                name: "capture"
                target: captureButton
                barWindow: root.barWindow
                panelWidth: 340
                CapturePanel { active: ShellState.openPanel === "capture" }
            }
        }
    }

    // ---- AI agent: 5-hour plan usage; click for agents, usage, quick ask ----
    Component {
        id: cAgent
        BarButton {
            revealIndex: parent && parent.slot !== undefined ? parent.slot : 0
            revealed: root.revealed
            id: agentButton
            visible: Settings.bar.agent
            active: ShellState.openPanel === "agent"
            onClicked: ShellState.togglePanel("agent")

            // A small ring that fills with this 5-hour window's usage (white, yellow from 70%, red from 90%)
            Item {
                id: usageRing
                readonly property real used: Agent.fiveHour ? Math.min(1, Math.max(0, Agent.fiveHour.used)) : 0
                readonly property color tint: used >= 0.9 ? Theme.red : used >= 0.7 ? Theme.yellow : Theme.text
                implicitWidth: 16
                implicitHeight: 16
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath { // track
                        strokeWidth: 2.4
                        strokeColor: Qt.rgba(1, 1, 1, 0.18)
                        fillColor: "transparent"
                        PathAngleArc { centerX: 8; centerY: 8; radiusX: 6.6; radiusY: 6.6; startAngle: 0; sweepAngle: 360 }
                    }
                    ShapePath { // used
                        strokeWidth: 2.4
                        strokeColor: usageRing.tint
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathAngleArc { centerX: 8; centerY: 8; radiusX: 6.6; radiusY: 6.6; startAngle: -90; sweepAngle: Math.max(0.1, 360 * usageRing.used) }
                    }
                }
                Icon { visible: !Agent.fiveHour; anchors.centerIn: parent; text: "auto_awesome"; size: 9; fill: true; color: Theme.subtext }
            }
            Label {
                visible: Agent.fiveHour !== null && !root.compact
                text: Agent.fiveHour ? Math.round(Agent.fiveHour.used * 100) + "%" : ""
                color: usageRing.tint
            }

            Dropdown {
                name: "agent"
                target: agentButton
                barWindow: root.barWindow
                panelWidth: 400
                AgentPanel { active: ShellState.openPanel === "agent" }
            }
        }
    }

    // ---- Network ----
    readonly property var netDevices: Networking.devices.values
    readonly property var wired: netDevices.find(d => d.type === DeviceType.Wired && d.connected) || null
    readonly property var wifi: netDevices.find(d => d.type === DeviceType.Wifi && d.connected) || null
    readonly property var wifiNetwork: wifi ? wifi.networks.values.find(n => n.connected) || null : null

    Component {
        id: cNet
        BarButton {
            revealIndex: parent && parent.slot !== undefined ? parent.slot : 0
            revealed: root.revealed
            id: netButton
            active: ShellState.openPanel === "network"
            onClicked: ShellState.togglePanel("network")

            Icon {
                fill: true
                color: root.wired || root.wifi ? Theme.text : Theme.subtext
                text: {
                    if (root.wired)
                        return "lan";
                    if (!root.wifi)
                        return "wifi_off";
                    const raw = root.wifiNetwork ? root.wifiNetwork.signalStrength : 1;
                    const s = raw > 1 ? raw / 100 : raw;
                    return s > 0.75 ? "wifi" : s > 0.5 ? "network_wifi_3_bar" : s > 0.25 ? "network_wifi_2_bar" : "network_wifi_1_bar";
                }
            }

            Dropdown {
                name: "network"
                target: netButton
                barWindow: root.barWindow
                panelWidth: 400
                NetworkPanel { active: ShellState.openPanel === "network" }
            }
        }
    }

    // ---- Bluetooth ----
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool btOn: adapter !== null && adapter.enabled
    readonly property bool btConnected: Bluetooth.devices.values.some(d => d.connected)

    Component {
        id: cBt
        BarButton {
            revealIndex: parent && parent.slot !== undefined ? parent.slot : 0
            revealed: root.revealed
            id: btButton
            visible: root.adapter !== null
            active: ShellState.openPanel === "bluetooth"
            onClicked: ShellState.togglePanel("bluetooth")

            Icon {
                text: !root.btOn ? "bluetooth_disabled" : root.btConnected ? "bluetooth_connected" : "bluetooth"
                color: root.btOn ? Theme.text : Theme.subtext
            }

            Dropdown {
                name: "bluetooth"
                target: btButton
                barWindow: root.barWindow
                panelWidth: 400
                BluetoothPanel { active: ShellState.openPanel === "bluetooth" }
            }
        }
    }

    // ---- Sound: click = panel, right click = mute / unmute, scroll = volume ----
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
    readonly property bool muted: sink && sink.audio ? sink.audio.muted : true

    PwObjectTracker {
        objects: [root.sink]
    }

    Component {
        id: cSound
        BarButton {
            revealIndex: parent && parent.slot !== undefined ? parent.slot : 0
            revealed: root.revealed
            id: soundButton
            active: ShellState.openPanel === "sound"
            onClicked: mouse => {
                if ((mouse.button === Qt.RightButton || mouse.button === Qt.MiddleButton) && root.sink)
                    root.sink.audio.muted = !root.muted;
                else
                    ShellState.togglePanel("sound");
            }
            onScrolled: wheel => {
                if (root.sink)
                    root.sink.audio.volume = Math.max(0, Math.min(1, root.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)));
            }

            Icon {
                fill: true
                text: root.muted ? "volume_off" : root.volume < 0.01 ? "volume_mute" : root.volume < 0.5 ? "volume_down" : "volume_up"
                color: root.muted ? Theme.subtext : Theme.text
            }
            Label { visible: !root.compact; text: Math.round(root.volume * 100) + "%"; color: root.muted ? Theme.subtext : Theme.text }

            Dropdown {
                name: "sound"
                target: soundButton
                barWindow: root.barWindow
                panelWidth: 380
                SoundPanel { active: ShellState.openPanel === "sound" }
            }
        }
    }

    // ---- Displays (brightness, on/off, night light) ----
    Component {
        id: cDisplay
        BarButton {
            revealIndex: parent && parent.slot !== undefined ? parent.slot : 0
            revealed: root.revealed
            id: displayButton
            // the screen this bar is on (or any screen whose brightness can be set)
            readonly property string screenName: {
                const own = root.barWindow && root.barWindow.screen ? root.barWindow.screen.name : "";
                if (Displays.brightness[own] !== undefined)
                    return own;
                return Object.keys(Displays.brightness)[0] || "";
            }
            readonly property var level: Displays.brightness[screenName]
            active: ShellState.openPanel === "display"
            // click = panel, right click = night light on / off, scroll = brightness (5% steps)
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton && Displays.nightAvailable)
                    Displays.nightMode = !Displays.nightMode;
                else
                    ShellState.togglePanel("display");
            }
            onScrolled: wheel => {
                if (displayButton.level === undefined)
                    return;
                const now = Math.round(displayButton.level * 20);
                const next = Math.max(1, Math.min(20, now + (wheel.angleDelta.y > 0 ? 1 : -1)));
                Displays.setBrightness(displayButton.screenName, next / 20);
            }

            Icon {
                text: Displays.nightMode ? "nightlight"
                    : displayButton.level === undefined ? "desktop_windows"
                    : displayButton.level < 0.34 ? "brightness_low" : displayButton.level < 0.67 ? "brightness_medium" : "brightness_high"
                fill: Displays.nightMode || displayButton.level !== undefined
                color: Displays.nightMode ? "#ffb347" : Theme.text
            }
            Label {
                visible: displayButton.level !== undefined && !root.compact
                text: Math.round(displayButton.level * 100) + "%"
                color: Displays.nightMode ? "#ffb347" : Theme.text
            }

            Dropdown {
                name: "display"
                target: displayButton
                barWindow: root.barWindow
                panelWidth: 380
                DisplayPanel { active: ShellState.openPanel === "display" }
            }
        }
    }

    // ---- Battery ----
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.isLaptopBattery && battery.isPresent
    readonly property real percent: battery ? (battery.percentage > 1 ? battery.percentage : battery.percentage * 100) : 0
    readonly property bool charging: battery !== null && (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.FullyCharged || battery.state === UPowerDeviceState.PendingCharge)

    Component {
        id: cBattery
        BarButton {
            revealIndex: parent && parent.slot !== undefined ? parent.slot : 0
            revealed: root.revealed
            id: batteryButton
            visible: root.hasBattery
            active: ShellState.openPanel === "battery"
            // click = panel, right click = stay awake on / off
            onClicked: mouse => mouse.button === Qt.RightButton ? Idle.keepAwake = !Idle.keepAwake : ShellState.togglePanel("battery")

            Icon {
                fill: true
                rotation: 90
                text: {
                    if (root.charging)
                        return "battery_charging_full";
                    const bars = Math.round(root.percent / 100 * 6);
                    return bars >= 6 ? "battery_full" : "battery_" + bars + "_bar";
                }
                color: root.charging ? Theme.accent2 : root.percent <= 15 ? Theme.red : root.percent <= 30 ? Theme.yellow : Theme.text
            }
            Label { text: Math.round(root.percent) + "%" }
            Icon { visible: Idle.keepAwake; text: "coffee"; size: 14; fill: true; color: Theme.yellow } // stay awake is on

            Dropdown {
                name: "battery"
                target: batteryButton
                barWindow: root.barWindow
                panelWidth: 460
                BatteryPanel { active: ShellState.openPanel === "battery"; withDisplays: true }
            }
        }
    }

    // ---- Notifications: bell with unread count ----
    Component {
        id: cBell
        BarButton {
            revealIndex: parent && parent.slot !== undefined ? parent.slot : 0
            revealed: root.revealed
            id: bellButton
            active: ShellState.openPanel === "notifications"
            // click = the list, right click = silent mode on / off
            onClicked: mouse => mouse.button === Qt.RightButton ? Notifs.setDnd(!Notifs.dnd) : ShellState.togglePanel("notifications")

            Item {
                implicitWidth: bell.implicitWidth
                implicitHeight: bell.implicitHeight

                Icon {
                    id: bell
                    text: Notifs.dnd ? "notifications_off" : Notifs.unread > 0 ? "notifications_unread" : "notifications"
                    fill: Notifs.unread > 0
                    color: Notifs.dnd ? Theme.subtext : Notifs.unread > 0 ? Theme.accent : Theme.text
                }

                Rectangle {
                    visible: Notifs.unread > 0 && !Notifs.dnd
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.rightMargin: -5
                    anchors.topMargin: -3
                    width: Math.max(13, badge.implicitWidth + 6)
                    height: 13
                    radius: 7
                    color: Theme.red

                    Label {
                        id: badge
                        anchors.centerIn: parent
                        text: Notifs.unread > 9 ? "9+" : Notifs.unread
                        font.pixelSize: 8
                        font.weight: Font.Bold
                        color: "white"
                    }
                }
            }

            Dropdown {
                name: "notifications"
                target: bellButton
                barWindow: root.barWindow
                panelWidth: 400
                NotificationPanel { active: ShellState.openPanel === "notifications" }
            }
        }
    }

}
