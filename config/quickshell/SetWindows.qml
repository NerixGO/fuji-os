import QtQuick
import QtQuick.Layouts

// Fuji Settings → Windows
ColumnLayout {
    spacing: 22

    SSection {
        title: "Layout"
        resetGroup: "windows"
        resetKeys: ["gapsIn", "gapsOut", "rounding"]
        SRange { divider: false; icon: "space_bar"; title: "Gap between windows"; from: 0; to: 40; unit: " px"; value: Settings.windows.gapsIn; onChanged: v => { Settings.windows.gapsIn = v; Settings.save(); } }
        SRange { icon: "fit_screen"; title: "Gap around the screen"; subtitle: "Wallpaper visible around the windows"; from: 0; to: 80; unit: " px"; value: Settings.windows.gapsOut; onChanged: v => { Settings.windows.gapsOut = v; Settings.save(); } }
        SRange { icon: "rounded_corner"; title: "Window corners"; from: 0; to: 30; unit: " px"; value: Settings.windows.rounding; onChanged: v => { Settings.windows.rounding = v; Settings.save(); } }
    }

    SSection {
        title: "Border & glow"
        resetGroup: "windows"
        resetKeys: ["border", "gradientBorder", "glow", "glowStrength", "glowRange"]
        SRange { divider: false; icon: "border_outer"; title: "Border width"; from: 0; to: 8; unit: " px"; value: Settings.windows.border; onChanged: v => { Settings.windows.border = v; Settings.save(); } }
        SSwitch { icon: "gradient"; title: "Gradient border"; subtitle: "First accent → second accent around the focused window"; checked: Settings.windows.gradientBorder; onToggled: v => { Settings.windows.gradientBorder = v; Settings.save(); } }
        SSwitch { icon: "flare"; title: "Glow"; subtitle: "Accent-colored halo around the focused window"; checked: Settings.windows.glow; onToggled: v => { Settings.windows.glow = v; Settings.save(); } }
        SRange { visible: Settings.windows.glow; icon: "brightness_7"; title: "Glow strength"; from: 0.1; to: 1; step: 0.05; percent: true; value: Settings.windows.glowStrength; onChanged: v => { Settings.windows.glowStrength = v; Settings.save(); } }
        SRange { visible: Settings.windows.glow; icon: "radio_button_unchecked"; title: "Glow size"; from: 4; to: 50; unit: " px"; value: Settings.windows.glowRange; onChanged: v => { Settings.windows.glowRange = v; Settings.save(); } }
    }

    SSection {
        title: "Depth"
        hint: "shadows and dimming"
        resetGroup: "windows"
        resetKeys: ["shadow", "shadowRange", "dimInactive", "dimStrength", "inactiveOpacity"]
        SSwitch { divider: false; icon: "shadow"; title: "Shadows"; checked: Settings.windows.shadow; onToggled: v => { Settings.windows.shadow = v; Settings.save(); } }
        SRange { visible: Settings.windows.shadow; icon: "blur_circular"; title: "Shadow size"; from: 4; to: 60; unit: " px"; value: Settings.windows.shadowRange; onChanged: v => { Settings.windows.shadowRange = v; Settings.save(); } }
        SSwitch { icon: "brightness_6"; title: "Dim unfocused windows"; subtitle: "Darkens every window except the one you're using"; checked: Settings.windows.dimInactive; onToggled: v => { Settings.windows.dimInactive = v; Settings.save(); } }
        SRange { visible: Settings.windows.dimInactive; icon: "contrast"; title: "Dim strength"; from: 0.05; to: 0.6; step: 0.01; percent: true; value: Settings.windows.dimStrength; onChanged: v => { Settings.windows.dimStrength = v; Settings.save(); } }
        SRange { icon: "opacity"; title: "Unfocused window opacity"; subtitle: "See-through unfocused windows (100 % = solid)"; from: 0.5; to: 1; step: 0.02; percent: true; value: Settings.windows.inactiveOpacity; onChanged: v => { Settings.windows.inactiveOpacity = v; Settings.save(); } }
    }

    SSection {
        title: "Blur"
        hint: "frosted glass behind the bar, panels and translucent windows"
        resetGroup: "windows"
        resetKeys: ["blur", "blurSize", "blurPasses"]
        SSwitch { divider: false; icon: "blur_on"; title: "Blur"; checked: Settings.windows.blur; onToggled: v => { Settings.windows.blur = v; Settings.save(); } }
        SRange { visible: Settings.windows.blur; icon: "blur_medium"; title: "Blur size"; from: 1; to: 15; value: Settings.windows.blurSize; onChanged: v => { Settings.windows.blurSize = v; Settings.save(); } }
        SRange { visible: Settings.windows.blur; icon: "blur_linear"; title: "Blur passes"; subtitle: "More = smoother, uses more GPU"; from: 1; to: 4; value: Settings.windows.blurPasses; onChanged: v => { Settings.windows.blurPasses = v; Settings.save(); } }
    }

    SSection {
        title: "Animations"
        resetGroup: "windows"
        resetKeys: ["animations", "animSpeed"]
        SSwitch { divider: false; icon: "animation"; title: "Animations"; subtitle: "Windows pop in, workspaces slide"; checked: Settings.windows.animations; onToggled: v => { Settings.windows.animations = v; Settings.save(); } }
        SChoice {
            visible: Settings.windows.animations
            icon: "speed"
            title: "Animation speed"
            options: [{ value: "relaxed", label: "Relaxed" }, { value: "smooth", label: "Smooth" }, { value: "snappy", label: "Snappy" }]
            selected: Settings.windows.animSpeed
            onPicked: v => { Settings.windows.animSpeed = v; Settings.save(); }
        }
    }

    SSection {
        title: "Fullscreen"
        resetGroup: "windows"
        resetKeys: ["fullscreenCorner"]
        SSwitch {
            divider: false
            icon: "fullscreen_exit"
            title: "Leave fullscreen with the mouse"
            subtitle: "Rest the pointer in the top-right corner for a moment: an \"Exit fullscreen\" button appears — click it. Games that capture the mouse (CS2, …) can't reach the corner, so it never triggers by accident. Keyboard: Super+F."
            checked: Settings.windows.fullscreenCorner
            onToggled: v => { Settings.windows.fullscreenCorner = v; Settings.save(); }
        }
    }

    SSection {
        title: "Mouse on windows"
        SRow {
            divider: false
            icon: "open_with"
            title: "Move a window"
            subtitle: "Drag its title bar, or Super + left drag anywhere on it"
        }
        SRow {
            icon: "open_in_full"
            title: "Resize a window"
            subtitle: "Drag its border or a corner, or Super + right drag"
        }
    }
}
