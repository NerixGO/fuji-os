pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Monitors (on/off, brightness) and night light.
// Brightness: laptop panel via brightnessctl, external monitors via DDC/CI (ddcutil).
// Night light: hyprsunset (only if installed).
Singleton {
    id: root

    property var monitors: []      // `hyprctl monitors all -j`
    property var ddcBus: ({})      // connector name -> i2c bus number
    property var brightness: ({})  // connector name -> 0..1 (missing = not controllable)
    property var saved: ({})       // connector name -> { mode, position, scale } to restore after turning off

    property bool nightAvailable: false
    property bool nightMode: false
    property int temperature: 4500 // Kelvin; lower = warmer

    readonly property int enabledCount: monitors.filter(m => !m.disabled).length
    readonly property var scales: [1, 1.25, 1.5, 2] // keep the logical size whole for 1080p/1440p/4K

    property var overrides: ({})   // connector name -> { mode, scale }, saved to ~/.config/hypr/monitors.conf

    function isLaptop(m) {
        return m.name.startsWith("eDP") || m.name.startsWith("LVDS");
    }

    function refresh() {
        monitorsProc.running = true;
        sunsetCheck.running = true;
        laptopBrightness.running = true;
        for (const name in ddcBus)
            readDdc(name);
    }

    // ---- On / off ----
    function setEnabled(m, on) {
        if (on || enabledCount > 1)
            dropPositionsKeepingOrder();
        if (on) {
            const o = overrides[m.name];
            const s = saved[m.name] || { mode: o && o.mode ? o.mode : "preferred", position: "auto", scale: o && o.scale ? String(o.scale) : "auto" };
            // disabled = false is required: otherwise the earlier "disabled" rule stays in effect
            hyprEval(`hl.monitor({ output = "${m.name}", disabled = false, mode = "${s.mode}", position = "${s.position}", scale = "${s.scale}" })`);
        } else {
            if (enabledCount <= 1)
                return; // never turn off the last screen
            const s = Object.assign({}, saved);
            s[m.name] = { mode: `${m.width}x${m.height}@${m.refreshRate.toFixed(2)}`, position: `${m.x}x${m.y}`, scale: String(m.scale) };
            saved = s;
            hyprEval(`hl.monitor({ output = "${m.name}", disabled = true })`);
        }
        // Remembered, so a config reload (or the next login) keeps it that way
        const off = Object.assign({}, disabledOutputs);
        if (on) delete off[m.name]; else off[m.name] = true;
        disabledOutputs = off;
        writeOverrides();
        refreshLater.restart();
        relayout.restart();
    }

    // Put the screens back side by side once a change has taken effect; see layoutMonitors()
    // in hyprland.lua
    Timer {
        id: relayout
        interval: 400
        onTriggered: root.hyprEval("layoutMonitors()")
    }

    function hyprEval(lua) {
        Quickshell.execDetached(["hyprctl", "eval", lua]);
    }

    // ---- Mode: resolution, refresh rate, scale, rotation, VRR, mirroring ----
    function currentMode(m) {
        return `${m.width}x${m.height}@${m.refreshRate.toFixed(2)}`;
    }

    // Resolutions the screen supports, biggest first: ["2560x1440", "1920x1080", ...]
    function resolutions(m) {
        const seen = [];
        for (const mode of m.availableModes || []) {
            const r = mode.split("@")[0];
            if (!seen.includes(r))
                seen.push(r);
        }
        return seen.sort((a, b) => {
            const [aw, ah] = a.split("x").map(Number), [bw, bh] = b.split("x").map(Number);
            return bw * bh - aw * ah;
        });
    }

    // Refresh rates at a resolution (default: the current one), e.g. [{ hz: 60, mode: "1920x1080@60.00" }, ...]
    function rates(m, resolution) {
        const prefix = (resolution || `${m.width}x${m.height}`) + "@";
        const best = {};
        for (const mode of m.availableModes || []) {
            if (!mode.startsWith(prefix))
                continue;
            const exact = parseFloat(mode.slice(prefix.length));
            const hz = Math.round(exact);
            if (!best[hz] || exact > best[hz])
                best[hz] = exact;
        }
        return Object.keys(best).map(hz => ({ hz: parseInt(hz), mode: prefix + best[hz].toFixed(2) })).sort((a, b) => a.hz - b.hz);
    }

    function setRate(m, mode) {
        applyMode(m, { mode: mode });
    }
    function setScale(m, scale) {
        applyMode(m, { scale: scale });
    }
    // New resolution at the highest refresh rate it supports
    function setResolution(m, resolution) {
        const r = rates(m, resolution);
        if (r.length)
            applyMode(m, { mode: r[r.length - 1].mode });
    }
    function setTransform(m, transform) {
        applyMode(m, { transform: transform });
    }
    function setVrr(m, vrr) {
        applyMode(m, { vrr: vrr });
    }
    function setMirror(m, target) { // "" = extend (no mirroring)
        applyMode(m, { mirror: target });
    }

    // Current settings of a screen, with the saved ones on top
    function spec(m) {
        const o = overrides[m.name] || {};
        return {
            mode: o.mode || currentMode(m),
            scale: o.scale !== undefined ? o.scale : m.scale,
            transform: o.transform !== undefined ? o.transform : (m.transform || 0),
            vrr: o.vrr !== undefined ? o.vrr : (m.vrr ? 1 : 0),
            mirror: o.mirror !== undefined ? o.mirror : ""
        };
    }

    function applyMode(m, changes) {
        if (changes.scale !== undefined || changes.mode !== undefined || changes.transform !== undefined)
            dropPositionsKeepingOrder();
        const s = Object.assign(spec(m), changes);
        const mirror = s.mirror ? `, mirror = "${s.mirror}"` : "";
        hyprEval(`hl.monitor({ output = "${m.name}", disabled = false, mode = "${s.mode}", position = "${m.x}x${m.y}", scale = ${s.scale}, transform = ${s.transform}, vrr = ${s.vrr}${mirror} })`);
        const o = Object.assign({}, overrides);
        o[m.name] = s;
        overrides = o;
        writeOverrides();
        refreshLater.restart();
        relayout.restart();
    }

    // ~/.config/hypr/monitors.conf: "<output> <mode> <scale> <transform> <vrr> <mirror|->" and "<output> disabled"
    property var disabledOutputs: ({})
    function writeOverrides() {
        const lines = Object.keys(overrides).map(name => {
            const o = overrides[name];
            return `${name} ${o.mode} ${o.scale} ${o.transform || 0} ${o.vrr || 0} ${o.mirror || "-"}`;
        }).concat(Object.keys(disabledOutputs).map(name => `${name} disabled`));
        overridesFile.setText(lines.join("\n") + "\n");
    }

    // ---- Arrangement (Fuji Settings → Displays): order left → right and vertical alignment ----
    property var order: []      // output names
    property string align: "top"
    property var positions: ({}) // output name → { x, y }: placed by dragging (wins over order / align)
    property string primary: ""  // the main screen: workspaces 1–5, the cursor at login, X11 apps / games
    function writeLayout() {
        let text = `order ${order.join(" ")}\nalign ${align}\n` + (primary ? `primary ${primary}\n` : "");
        for (const name of Object.keys(positions))
            text += `pos ${name} ${Math.round(positions[name].x)} ${Math.round(positions[name].y)}\n`;
        layoutFile.setText(text);
        layoutApply.restart();
    }
    function setArrangement(newOrder, newAlign) {
        order = newOrder;
        align = newAlign;
        writeLayout();
    }
    // Exact spots (logical pixels), e.g. from dragging the screens in Fuji Settings
    function setPositions(map) {
        positions = map;
        writeLayout();
    }
    // A screen changed size (scale, resolution, rotation) or went on / off: dragged spots would
    // overlap, so back to side by side, keeping their left → right order
    function dropPositionsKeepingOrder() {
        const names = Object.keys(positions);
        if (names.length === 0)
            return;
        const sorted = names.sort((a, b) => positions[a].x - positions[b].x);
        order = sorted.concat(order.filter(n => sorted.indexOf(n) < 0));
        positions = {};
        writeLayout();
    }
    // The main screen (hyprland.lua reads it when the config loads: reload it)
    function setPrimary(name) {
        primary = name;
        writeLayout();
        primaryReload.restart();
    }
    Timer {
        id: primaryReload
        interval: 250 // after the file is written
        onTriggered: Quickshell.execDetached(["hyprctl", "reload"])
    }
    // Back to "side by side in order"
    function clearPositions() {
        positions = {};
        writeLayout();
    }
    // Logical size of a screen (scale and rotation applied)
    function logicalSize(m) {
        const turned = (m.transform || 0) % 2 === 1;
        const w = turned ? m.height : m.width, h = turned ? m.width : m.height;
        return { w: Math.round(w / (m.scale || 1)), h: Math.round(h / (m.scale || 1)) };
    }
    Timer {
        id: layoutApply
        interval: 100 // after the file is written
        onTriggered: {
            root.hyprEval("reloadScreenLayout()");
            refreshLater.restart();
        }
    }
    FileView {
        id: layoutFile
        path: Quickshell.env("HOME") + "/.config/hypr/screen_layout"
        printErrors: false // optional file
        onLoaded: {
            const pos = {};
            for (const line of text().split("\n")) {
                const f = line.trim().split(/\s+/);
                if (f[0] === "order")
                    root.order = f.slice(1);
                else if (f[0] === "align")
                    root.align = f[1] || "top";
                else if (f[0] === "primary")
                    root.primary = f[1] || "";
                else if (f[0] === "pos" && f.length === 4)
                    pos[f[1]] = { x: parseInt(f[2]), y: parseInt(f[3]) };
            }
            root.positions = pos;
        }
    }

    FileView {
        id: overridesFile
        path: Quickshell.env("HOME") + "/.config/hypr/monitors.conf"
        onLoaded: {
            const o = {}, off = {};
            for (const line of text().split("\n")) {
                const f = line.trim().split(/\s+/);
                if (f.length === 2 && f[1] === "disabled")
                    off[f[0]] = true;
                else if (f.length >= 3)
                    o[f[0]] = { mode: f[1], scale: parseFloat(f[2]), transform: parseInt(f[3] || "0"), vrr: parseInt(f[4] || "0"), mirror: f[5] && f[5] !== "-" ? f[5] : "" };
            }
            root.overrides = o;
            root.disabledOutputs = off;
        }
    }

    // ---- Brightness ----
    function setBrightness(name, value) {
        const b = Object.assign({}, brightness);
        b[name] = value;
        brightness = b;
        pending[name] = Math.round(value * 100);
        applyBrightness.restart(); // debounce: DDC/CI is slow
    }

    property var pending: ({})

    Timer {
        id: applyBrightness
        interval: 200
        onTriggered: {
            for (const name in root.pending) {
                const pct = root.pending[name];
                if (root.ddcBus[name] !== undefined)
                    Quickshell.execDetached(["ddcutil", "--bus", String(root.ddcBus[name]), "--noverify", "setvcp", "10", String(pct)]);
                else
                    Quickshell.execDetached(["brightnessctl", "-q", "set", Math.max(pct, 5) + "%"]);
            }
            root.pending = {};
        }
    }

    function readDdc(name) {
        const proc = ddcReader.createObject(root, { name: name, bus: ddcBus[name] });
        proc.running = true;
    }

    Component {
        id: ddcReader

        Process {
            id: reader
            property string name
            property int bus
            command: ["ddcutil", "--bus", String(bus), "--brief", "getvcp", "10"]
            stdout: StdioCollector {
                onStreamFinished: {
                    // "VCP 10 C 50 100"
                    const f = this.text.trim().split(/\s+/);
                    if (f[0] === "VCP" && f.length >= 5) {
                        const b = Object.assign({}, root.brightness);
                        b[reader.name] = parseInt(f[3]) / parseInt(f[4]);
                        root.brightness = b;
                    }
                    reader.destroy();
                }
            }
        }
    }

    Process {
        id: monitorsProc
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.monitors = JSON.parse(this.text);
                } catch (e) {}
            }
        }
    }

    Timer {
        id: refreshLater
        interval: 800
        onTriggered: root.refresh()
    }

    Process {
        id: laptopBrightness
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                const pct = this.text.split(",")[3];
                const laptop = root.monitors.find(m => root.isLaptop(m));
                if (pct && laptop) {
                    const b = Object.assign({}, root.brightness);
                    b[laptop.name] = parseInt(pct) / 100;
                    root.brightness = b;
                }
            }
        }
    }

    // Which external monitors speak DDC/CI, and on which i2c bus (slow, so only once at startup)
    Process {
        running: true
        command: ["ddcutil", "detect", "--brief"]
        stdout: StdioCollector {
            onStreamFinished: {
                const buses = {};
                let bus = null, valid = false;
                for (const line of this.text.split("\n")) {
                    if (/^Display \d+/.test(line))
                        valid = true;
                    else if (/^Invalid display/.test(line))
                        valid = false;
                    const b = line.match(/I2C bus:\s+\/dev\/i2c-(\d+)/);
                    if (b)
                        bus = parseInt(b[1]);
                    const c = line.match(/DRM connector:\s+card\d+-(\S+)/);
                    if (c && valid && bus !== null)
                        buses[c[1]] = bus;
                }
                root.ddcBus = buses;
                root.refresh();
            }
        }
    }

    // ---- Night light ----
    Process {
        id: sunsetCheck
        running: true
        command: ["sh", "-c", "command -v hyprsunset"]
        onExited: code => root.nightAvailable = code === 0
    }

    Process {
        id: sunset
        running: root.nightMode && root.nightAvailable
        command: ["hyprsunset", "-t", String(root.temperature)]
    }

    // Restart hyprsunset when the temperature changes (debounced while dragging)
    onTemperatureChanged: if (nightMode) restartSunset.restart()

    Timer {
        id: restartSunset
        interval: 300
        onTriggered: {
            sunset.running = false;
            startSunset.restart();
        }
    }

    Timer {
        id: startSunset
        interval: 250
        onTriggered: sunset.running = Qt.binding(() => root.nightMode && root.nightAvailable)
    }

    Component.onCompleted: monitorsProc.running = true
}
