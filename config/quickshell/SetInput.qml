import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Fuji Settings → Keyboard & mouse
ColumnLayout {
    id: page
    spacing: 22

    property var devices: ({ mice: [], keyboards: [] })
    Process {
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text);
                    page.devices = {
                        mice: d.mice.filter(m => !/virtual|ydotool/i.test(m.name)),
                        keyboards: d.keyboards.filter(k => !/virtual|power button|video bus|ydotool|sleep button|hotkeys|consumer control|system control|wmi/i.test(k.name))
                    };
                } catch (e) {}
            }
        }
    }
    function pretty(name) {
        return name.replace(/-/g, " ").replace(/\b\w/g, c => c.toUpperCase());
    }

    SSection {
        title: "Keyboard layouts"
        hint: "Super+Space or click the layout in the bar to switch"
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            KeyboardPanel { active: true }
        }
        SChoice {
            icon: "keyboard_command_key"
            title: "Also switch layouts with"
            options: [{ value: "", label: "Only Super+Space" }, { value: "grp:alt_shift_toggle", label: "Alt+Shift" }, { value: "grp:ctrl_shift_toggle", label: "Ctrl+Shift" }, { value: "grp:win_space_toggle", label: "Win+Space" }, { value: "grp:caps_toggle", label: "Caps Lock" }]
            selected: Settings.input.layoutToggle
            onPicked: v => { Settings.input.layoutToggle = v; Settings.save(); }
        }
    }

    SSection {
        title: "Typing"
        resetGroup: "input"
        resetKeys: ["repeatRate", "repeatDelay", "capsLock", "numlock"]
        SRange { divider: false; icon: "keyboard_double_arrow_right"; title: "Key repeat rate"; subtitle: "Characters per second while a key is held"; from: 5; to: 80; unit: "/s"; value: Settings.input.repeatRate; onChanged: v => { Settings.input.repeatRate = v; Settings.save(); } }
        SRange { icon: "hourglass_top"; title: "Repeat delay"; subtitle: "How long to hold before it starts repeating"; from: 100; to: 1200; step: 25; unit: " ms"; value: Settings.input.repeatDelay; onChanged: v => { Settings.input.repeatDelay = v; Settings.save(); } }
        SChoice {
            icon: "keyboard_capslock"
            title: "Caps Lock key"
            options: [{ value: "default", label: "Caps Lock" }, { value: "ctrl", label: "Ctrl" }, { value: "escape", label: "Esc" }, { value: "swap", label: "Swap with Ctrl" }, { value: "off", label: "Off" }]
            selected: Settings.input.capsLock
            onPicked: v => { Settings.input.capsLock = v; Settings.save(); }
        }
        SSwitch { icon: "dialpad"; title: "Num Lock on at login"; checked: Settings.input.numlock; onToggled: v => { Settings.input.numlock = v; Settings.save(); } }
    }

    SSection {
        title: "Mouse"
        resetGroup: "input"
        resetKeys: ["sensitivity", "speed", "flatAccel", "naturalScroll", "scrollFactor", "leftHanded", "followMouse"]
        SRange {
            divider: false
            icon: "mouse"
            title: "Pointer speed"
            subtitle: "Fine tuning (Hyprland's own setting)"
            from: -1; to: 1; step: 0.05; decimals: 2
            value: Settings.input.sensitivity
            onChanged: v => { Settings.input.sensitivity = v; Settings.save(); }
        }
        SRange {
            icon: "speed"
            title: "Speed multiplier"
            subtitle: "Much slower or much faster than the setting above allows (1× = normal)"
            from: 0.2; to: 4; step: 0.05; decimals: 2; prefix: "×"
            value: Settings.input.speed
            onChanged: v => { Settings.input.speed = v; Settings.save(); }
        }
        SSwitch { icon: "trending_flat"; title: "Flat acceleration"; subtitle: "Same speed however fast you move (good for games). Ignored while the multiplier isn't 1×"; checked: Settings.input.flatAccel; onToggled: v => { Settings.input.flatAccel = v; Settings.save(); } }
        SRange { icon: "unfold_more"; title: "Scroll speed"; from: 0.2; to: 4; step: 0.1; decimals: 1; prefix: "×"; value: Settings.input.scrollFactor; onChanged: v => { Settings.input.scrollFactor = v; Settings.save(); } }
        SSwitch { icon: "swap_vert"; title: "Natural scrolling"; subtitle: "Content moves with your finger, like on a phone"; checked: Settings.input.naturalScroll; onToggled: v => { Settings.input.naturalScroll = v; Settings.save(); } }
        SSwitch { icon: "back_hand"; title: "Left-handed"; subtitle: "Swaps the left and right buttons"; checked: Settings.input.leftHanded; onToggled: v => { Settings.input.leftHanded = v; Settings.save(); } }
        SSwitch { icon: "center_focus_weak"; title: "Focus follows mouse"; subtitle: "Off: click a window to focus it"; checked: Settings.input.followMouse; onToggled: v => { Settings.input.followMouse = v; Settings.save(); } }
    }

    SSection {
        title: "Touchpad"
        resetGroup: "input"
        resetKeys: ["tapToClick", "touchpadNaturalScroll", "touchpadScrollFactor", "disableWhileTyping", "middleEmulation"]
        SSwitch { divider: false; icon: "ads_click"; title: "Tap to click"; checked: Settings.input.tapToClick; onToggled: v => { Settings.input.tapToClick = v; Settings.save(); } }
        SSwitch { icon: "touch_app"; title: "Natural scrolling"; checked: Settings.input.touchpadNaturalScroll; onToggled: v => { Settings.input.touchpadNaturalScroll = v; Settings.save(); } }
        SRange { icon: "unfold_more"; title: "Scroll speed"; from: 0.2; to: 4; step: 0.1; decimals: 1; prefix: "×"; value: Settings.input.touchpadScrollFactor; onChanged: v => { Settings.input.touchpadScrollFactor = v; Settings.save(); } }
        SSwitch { icon: "keyboard_hide"; title: "Off while typing"; subtitle: "Ignores the touchpad for a moment after key presses"; checked: Settings.input.disableWhileTyping; onToggled: v => { Settings.input.disableWhileTyping = v; Settings.save(); } }
        SSwitch { icon: "touch_double"; title: "Middle click"; subtitle: "Pressing left and right together = middle click"; checked: Settings.input.middleEmulation; onToggled: v => { Settings.input.middleEmulation = v; Settings.save(); } }
    }

    SSection {
        title: "Cursor"
        resetGroup: "input"
        resetKeys: ["cursorSize"]
        SChoice {
            divider: false
            icon: "arrow_selector_tool"
            title: "Cursor size"
            options: [24, 28, 30, 32, 36, 42, 48].map(n => ({ value: n, label: String(n) }))
            selected: Settings.input.cursorSize
            onPicked: v => { Settings.input.cursorSize = v; Settings.save(); }
        }
    }

    SSection {
        title: "Connected devices"
        Repeater {
            model: page.devices.mice.concat(page.devices.keyboards.map(k => Object.assign({ keyboard: true }, k)))
            SRow {
                required property var modelData
                required property int index
                divider: index > 0
                implicitHeight: 44
                icon: modelData.keyboard ? "keyboard" : /touchpad/i.test(modelData.name) ? "touchpad_mouse" : "mouse"
                title: page.pretty(modelData.name)
                subtitle: modelData.keyboard ? (modelData.active_keymap || "") : ""
            }
        }
    }
}
