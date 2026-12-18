pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Keyboard layouts: the configured list (~/.config/hypr/kb_layouts, read by hyprland.lua),
// the active one, and every layout xkb knows about (for "Add layout")
Singleton {
    id: kb

    property var layouts: ["us", "ru"]
    property int activeIndex: 0
    readonly property string activeCode: layouts[activeIndex] || layouts[0] || "us"
    readonly property var catalog: parseCatalog(catalogFile.text())

    function parseCatalog(text) {
        const out = [];
        let inLayouts = false;
        for (const line of text.split("\n")) {
            if (line.startsWith("!")) {
                inLayouts = line.trim() === "! layout";
                continue;
            }
            const m = inLayouts && line.match(/^\s+(\S+)\s+(.+)$/);
            if (m && m[1] !== "custom")
                out.push({ code: m[1], name: m[2].trim() });
        }
        return out.sort((a, b) => a.name.localeCompare(b.name));
    }

    function nameOf(code) {
        const entry = catalog.find(c => c.code === code);
        return entry ? entry.name : code.toUpperCase();
    }

    function switchTo(index) {
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "current", String(index)]);
    }

    function next() {
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "current", "next"]);
    }

    function save(list) {
        layouts = list;
        layoutsFile.setText(list.join(",") + "\n");
        Quickshell.execDetached(["hyprctl", "eval", `hl.config({ input = { kb_layout = "${list.join(",")}" } })`]);
        refresh.running = true;
    }

    function add(code) {
        if (!layouts.includes(code))
            save(layouts.concat([code]));
    }

    function remove(index) {
        if (layouts.length > 1)
            save(layouts.filter((_, i) => i !== index));
    }

    FileView {
        id: layoutsFile
        path: Quickshell.env("HOME") + "/.config/hypr/kb_layouts"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const list = text().trim().split(",").filter(s => s !== "");
            if (list.length > 0)
                kb.layouts = list;
        }
    }

    FileView {
        id: catalogFile
        path: "/usr/share/X11/xkb/rules/base.lst"
        blockLoading: true
    }

    Process {
        id: refresh
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const main = JSON.parse(this.text).keyboards.find(k => k.main);
                    if (main)
                        kb.activeIndex = main.active_layout_index;
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activelayout")
                refresh.running = true;
        }
    }
}
