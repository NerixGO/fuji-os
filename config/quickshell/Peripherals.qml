pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower

// Batteries of connected devices other than the laptop's own: wireless keyboards, mice,
// headphones, controllers, phones… (whatever UPower / BlueZ report)
Singleton {
    id: root

    readonly property var devices: UPower.devices.values.filter(d => !d.isLaptopBattery
        && d.type !== UPowerDeviceType.LinePower && d.isPresent && percent(d) > 0)

    function percent(d) {
        return d.percentage > 1 ? d.percentage : d.percentage * 100;
    }

    function charging(d) {
        return d.state === UPowerDeviceState.Charging || d.state === UPowerDeviceState.PendingCharge
            || d.state === UPowerDeviceState.FullyCharged;
    }

    function name(d) {
        return d.model || d.nativePath || "Device";
    }

    function icon(d) {
        switch (d.type) {
        case UPowerDeviceType.Keyboard: return "keyboard";
        case UPowerDeviceType.Mouse: return "mouse";
        case UPowerDeviceType.Touchpad: return "touchpad_mouse";
        case UPowerDeviceType.Headset:
        case UPowerDeviceType.Headphones: return "headphones";
        case UPowerDeviceType.Speakers:
        case UPowerDeviceType.OtherAudio: return "speaker";
        case UPowerDeviceType.GamingInput: return "sports_esports";
        case UPowerDeviceType.Phone: return "smartphone";
        case UPowerDeviceType.Tablet: return "tablet";
        case UPowerDeviceType.Pen: return "stylus";
        case UPowerDeviceType.Wearable: return "watch";
        default: return "bluetooth";
        }
    }

    function color(d) {
        const p = percent(d);
        return charging(d) ? Theme.accent2 : p <= 15 ? Theme.red : p <= 30 ? Theme.yellow : Theme.subtext;
    }
}
