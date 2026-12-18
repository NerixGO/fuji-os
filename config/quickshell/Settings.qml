pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Fuji settings: ~/.config/fuji/settings.json. Everything in the shell reads from here, so a
// change in the settings app shows up everywhere at once. Hyprland's part is written to
// ~/.config/hypr/fuji.lua and applied live (applyFuji() in hyprland.lua).
Singleton {
    id: root

    property alias theme: adapter.theme
    property alias windows: adapter.windows
    property alias input: adapter.input
    property alias bar: adapter.bar
    property alias notifications: adapter.notifications
    property alias apps: adapter.apps
    property alias shortcuts: adapter.shortcuts
    property alias sound: adapter.sound
    property alias weather: adapter.weather

    readonly property var presets: [
        { id: "fuji", name: "Fuji", accent: "#33ccff", accent2: "#00ff99" },
        { id: "ember", name: "Ember", accent: "#ff5f57", accent2: "#ffb347" },
        { id: "blood", name: "Fallen", accent: "#c1121f", accent2: "#f4a261" },
        { id: "sakura", name: "Sakura", accent: "#f5a3c7", accent2: "#c79bf2" },
        { id: "ocean", name: "Ocean", accent: "#4f8cff", accent2: "#33e1ff" },
        { id: "aurora", name: "Aurora", accent: "#5eead4", accent2: "#a78bfa" },
        { id: "forest", name: "Forest", accent: "#7bd88f", accent2: "#d4e157" },
        { id: "violet", name: "Violet", accent: "#9d7cff", accent2: "#ff79c6" },
        { id: "gold", name: "Gold", accent: "#f9d56e", accent2: "#fab387" },
        { id: "nord", name: "Nord", accent: "#88c0d0", accent2: "#a3be8c" },
        { id: "tokyo", name: "Tokyo", accent: "#7aa2f7", accent2: "#bb9af7" },
        { id: "mono", name: "Mono", accent: "#e6e6f0", accent2: "#8a8fa8" }
    ]

    // Anything Fuji Settings opens (folders, mixer, terminals…) floats, centered, like the settings
    // window: Hyprland starts it with float rules (~/.config/fuji/system/fuji-float)
    function openFloating(cmd, size) {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/fuji/system/fuji-float", "--size", size || "1000x680", cmd]);
    }
    function openFolder(path) {
        openFloating((apps.files || "dolphin") + " '" + path.replace(/'/g, "'\\''") + "'", "1100x700");
    }
    function openInTerminal(command, size) {
        openFloating((apps.terminal || "kitty") + " -e " + command, size || "900x560");
    }

    function setPreset(p) {
        theme.preset = p.id;
        theme.accent = p.accent;
        theme.accent2 = p.accent2;
    }

    // ---- Defaults (for "Reset to default") ----
    readonly property var defaults: ({
        theme: { preset: "fuji", accent: "#33ccff", accent2: "#00ff99", barOpacity: 0.8, panelOpacity: 0.95, radius: 11, font: "Inter Variable" },
        windows: { gapsIn: 8, gapsOut: 28, border: 2, rounding: 14, gradientBorder: true, glow: true, glowStrength: 0.55, glowRange: 20,
            shadow: true, shadowRange: 28, dimInactive: true, dimStrength: 0.22, inactiveOpacity: 1.0, blur: true, blurSize: 7, blurPasses: 3,
            animations: true, animSpeed: "smooth", fullscreenCorner: true },
        input: { sensitivity: 0, speed: 1.0, flatAccel: false, naturalScroll: false, touchpadNaturalScroll: false, tapToClick: true,
            scrollFactor: 1.0, touchpadScrollFactor: 1.0, leftHanded: false, middleEmulation: false, disableWhileTyping: true,
            repeatRate: 25, repeatDelay: 600, followMouse: true, cursorSize: 30, numlock: false, capsLock: "default", layoutToggle: "" },
        bar: { seconds: true, clock24: true, date: true, weather: false, media: true, agent: false, windowTitle: true, tray: true, autoHideStatus: true,
            shy: ["agent", "mic", "capture", "|", "network", "bluetooth", "|", "sound", "display", "battery", "|", "bell"], shyHidden: [] },
        notifications: { timeout: 5, position: "top-right", maxVisible: 4, criticalStay: true, muted: [] },
        apps: { terminal: "kitty", files: "dolphin", browser: "firefox", editor: "kate" },
        shortcuts: { overrides: ({}), custom: [] },
        sound: { volumeLimit: 1.0, volumeStep: 5 },
        weather: { enabled: true, units: "metric" }
    })

    // Reset a whole group, or only some of its keys
    function reset(group, keys) {
        const d = defaults[group];
        for (const k of (keys || Object.keys(d)))
            root[group][k] = JSON.parse(JSON.stringify(d[k]));
        save();
    }
    function isDefault(group, keys) {
        const d = defaults[group];
        return (keys || Object.keys(d)).every(k => JSON.stringify(root[group][k]) === JSON.stringify(d[k]));
    }

    // Scriptable: `qs ipc call fuji set windows.gapsOut 20`, `qs ipc call fuji get theme.accent`
    IpcHandler {
        target: "fuji"
        function set(key: string, value: string): void {
            const parts = key.split(".");
            const group = root[parts[0]];
            if (!group || parts.length !== 2 || group[parts[1]] === undefined)
                return;
            let v;
            try { v = JSON.parse(value); } catch (e) { v = value; }
            group[parts[1]] = v;
            root.save();
        }
        function get(key: string): string {
            const parts = key.split(".");
            const group = root[parts[0]];
            return group && parts.length === 2 ? JSON.stringify(group[parts[1]]) : "";
        }
        function reset(group: string): void {
            if (root.defaults[group])
                root.reset(group);
        }
    }

    // ---- Saving ----
    // Writes are debounced a little, so dragging a slider doesn't write the file 60 times a second
    Timer {
        id: saveTimer
        interval: 200
        onTriggered: {
            file.writeAdapter();
            root.writeHyprland();
        }
    }
    function save() {
        saveTimer.restart();
    }

    // JS value → Lua literal (strings, numbers, booleans, arrays, objects)
    function lua(v) {
        if (typeof v === "string")
            return JSON.stringify(v); // a JSON string literal is a valid Lua string literal here
        if (Array.isArray(v))
            return "{ " + v.map(x => lua(x)).join(", ") + " }";
        if (v !== null && typeof v === "object")
            return "{ " + Object.keys(v).map(k => `[${JSON.stringify(k)}] = ${lua(v[k])}`).join(", ") + " }";
        return String(v);
    }

    readonly property var capsOptions: ({ default: "", ctrl: "ctrl:nocaps", escape: "caps:escape", off: "caps:none", swap: "ctrl:swapcaps" })

    property string lastHypr: ""
    function writeHyprland() {
        const w = windows, i = input, a = apps;
        const kbOptions = [capsOptions[i.capsLock] || "", i.layoutToggle].filter(s => s).join(",");
        const values = {
            gaps_in: w.gapsIn, gaps_out: w.gapsOut, border_size: w.border, rounding: w.rounding,
            accent: String(theme.accent).replace("#", "").slice(-6), accent2: String(theme.accent2).replace("#", "").slice(-6),
            gradient_border: w.gradientBorder, glow: w.glow, glow_strength: w.glowStrength, glow_range: w.glowRange,
            shadow: w.shadow, shadow_range: w.shadowRange,
            dim_inactive: w.dimInactive, dim_strength: w.dimStrength, inactive_opacity: w.inactiveOpacity,
            blur: w.blur, blur_size: w.blurSize, blur_passes: w.blurPasses, animations: w.animations, anim_speed: w.animSpeed,
            fullscreen_corner: w.fullscreenCorner,
            sensitivity: i.sensitivity, speed: i.speed, flat_accel: i.flatAccel, natural_scroll: i.naturalScroll,
            touchpad_natural_scroll: i.touchpadNaturalScroll, tap_to_click: i.tapToClick,
            scroll_factor: i.scrollFactor, touchpad_scroll_factor: i.touchpadScrollFactor, left_handed: i.leftHanded,
            middle_emulation: i.middleEmulation, disable_while_typing: i.disableWhileTyping, numlock: i.numlock, kb_options: kbOptions,
            repeat_rate: i.repeatRate, repeat_delay: i.repeatDelay, follow_mouse: i.followMouse,
            cursor_size: i.cursorSize, terminal: a.terminal, file_manager: a.files, browser: a.browser, editor: a.editor,
            bind_overrides: shortcuts.overrides, custom_binds: shortcuts.custom,
            volume_limit: sound.volumeLimit, volume_step: sound.volumeStep
        };
        const body = "-- Written by Fuji Settings. Edit there (or here; it's read by hyprland.lua).\nreturn {\n"
            + Object.keys(values).map(k => `    ${k} = ${lua(values[k])},`).join("\n") + "\n}\n";
        if (body === lastHypr)
            return;
        const old = lastHypr;
        lastHypr = body;
        fujiLua.setText(body);
        // Shortcut changes need the binds rebuilt (a config reload); everything else applies live
        const bindsOf = t => (t.match(/    (bind_overrides|custom_binds) = .*/g) || []).join("\n");
        if (old !== "" && bindsOf(old) !== bindsOf(body))
            reloadLater.restart();
        else
            applyLater.restart();
        // Theme colors changed: redraw the lock screen's logo and colors (fuji-assets.py)
        const accents = /accent = [^\n]*\n\s*accent2 = [^\n]*/;
        if ((old.match(accents) || [""])[0] !== (body.match(accents) || [""])[0])
            Quickshell.execDetached(["python3", Quickshell.env("HOME") + "/.config/fuji/system/fuji-assets.py"]);
        if (!old.includes(`cursor_size = ${i.cursorSize},`)) {
            Quickshell.execDetached(["hyprctl", "setcursor", "Sweet-cursors", String(i.cursorSize)]);
            Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "cursor-size", String(i.cursorSize)]);
        }
    }
    Timer {
        id: applyLater
        interval: 60 // after fuji.lua is on disk
        onTriggered: Quickshell.execDetached(["hyprctl", "eval", "applyFuji()"])
    }
    Timer {
        id: reloadLater
        interval: 120
        onTriggered: Quickshell.execDetached(["hyprctl", "reload"])
    }

    FileView {
        id: fujiLua
        path: Quickshell.env("HOME") + "/.config/hypr/fuji.lua"
        blockLoading: true
        onLoaded: root.lastHypr = text()
    }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/fuji/settings.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                writeAdapter();
        }

        JsonAdapter {
            id: adapter

            property JsonObject theme: JsonObject {
                property string preset: "fuji"
                property string accent: "#33ccff"
                property string accent2: "#00ff99"
                property real barOpacity: 0.8
                property real panelOpacity: 0.95
                property int radius: 11
                property string font: "Inter Variable"
            }

            property JsonObject windows: JsonObject {
                property int gapsIn: 8
                property int gapsOut: 28
                property int border: 2
                property int rounding: 14
                property bool gradientBorder: true
                property bool glow: true
                property real glowStrength: 0.55 // 0..1: how bright the halo is
                property int glowRange: 20
                property bool shadow: true
                property int shadowRange: 28
                property bool dimInactive: true
                property real dimStrength: 0.22
                property real inactiveOpacity: 1.0
                property bool blur: true
                property int blurSize: 7
                property int blurPasses: 3
                property bool animations: true
                property string animSpeed: "smooth" // relaxed / smooth / snappy
                property bool fullscreenCorner: true // hold the pointer in the top-right corner to leave fullscreen
            }

            property JsonObject input: JsonObject {
                property real sensitivity: 0     // Hyprland's -1..1 offset
                property real speed: 1.0         // multiplier on top (custom acceleration curve), 0.2..4
                property bool flatAccel: false
                property bool naturalScroll: false
                property bool touchpadNaturalScroll: false
                property bool tapToClick: true
                property real scrollFactor: 1.0
                property real touchpadScrollFactor: 1.0
                property bool leftHanded: false
                property bool middleEmulation: false
                property bool disableWhileTyping: true
                property int repeatRate: 25
                property int repeatDelay: 600
                property bool followMouse: true
                property int cursorSize: 30
                property bool numlock: false
                property string capsLock: "default" // default / ctrl / escape / off / swap
                property string layoutToggle: ""     // xkb grp option, e.g. grp:alt_shift_toggle
            }

            property JsonObject bar: JsonObject {
                property bool seconds: true
                property bool clock24: true
                property bool date: true
                property bool weather: false
                property bool media: true
                property bool agent: false
                property bool windowTitle: true
                property bool tray: true
                property bool autoHideStatus: true // status icons slide out only while the cursor is on the bar
                // The shy bar (those status icons): their order ("|" = divider) and the hidden ones
                property var shy: ["agent", "mic", "capture", "|", "network", "bluetooth", "|", "sound", "display", "battery", "|", "bell"]
                property var shyHidden: []
            }

            property JsonObject notifications: JsonObject {
                property int timeout: 5 // seconds a pop-up stays
                property string position: "top-right"
                property int maxVisible: 4
                property bool criticalStay: true
                property var muted: [] // app names whose pop-ups are hidden
            }

            property JsonObject apps: JsonObject {
                property string terminal: "kitty"
                property string files: "dolphin"
                property string browser: "firefox"
                property string editor: "kate"
            }

            property JsonObject sound: JsonObject {
                property real volumeLimit: 1.0 // up to 1.5 = 150 %
                property int volumeStep: 5     // % per volume key press
            }

            property JsonObject weather: JsonObject {
                property bool enabled: true      // off: no weather anywhere (bar, calendar, lock screen), nothing fetched
                property string units: "metric"  // metric (°C, km/h) / imperial (°F, mph)
            }

            property JsonObject shortcuts: JsonObject {
                property var overrides: ({}) // shortcut name → new keys ("" = disabled)
                property var custom: []      // [{ keys, command, name }]
            }
        }
    }
}
