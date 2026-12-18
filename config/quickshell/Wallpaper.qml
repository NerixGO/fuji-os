pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Wallpaper drawn by Quickshell (Background.qml). Pictures come from ~/Pictures/wallpaper; the
// choice is saved in ~/.config/quickshell/wallpaper.json.
Singleton {
    id: root

    readonly property string folder: Quickshell.env("HOME") + "/Pictures/wallpaper"
    property string current: ""
    property var files: []
    property bool pickerOpen: false

    function set(path) {
        // Pre-blur it for the lock screen, so locking stays instant (~/.config/fuji/system/fuji-lock)
        prepareLock.restart();
        current = path;
        stateFile.setText(JSON.stringify({ path: path }) + "\n");
        linkForLock();
    }

    // The lock screen (hyprlock) shows ~/.cache/quickshell/wallpaper
    function linkForLock() {
        if (current !== "")
            Quickshell.execDetached(["sh", "-c", `mkdir -p "$HOME/.cache/quickshell" && ln -sf "$1" "$HOME/.cache/quickshell/wallpaper"`, "sh", current]);
    }

    function next() {
        if (files.length === 0)
            return;
        const i = files.indexOf(current);
        set(files[(i + 1) % files.length]);
    }

    function refresh() {
        lister.running = true;
    }

    Process {
        id: lister
        running: true
        command: ["sh", "-c", `mkdir -p "$1"; find "$1" -maxdepth 1 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) | sort`, "sh", root.folder]
        stdout: StdioCollector {
            onStreamFinished: {
                root.files = this.text.trim().split("\n").filter(s => s !== "");
                if (root.current === "" && root.files.length > 0)
                    root.current = root.files[0];
            }
        }
    }

    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.config/quickshell/wallpaper.json"
        onLoaded: {
            try {
                root.current = JSON.parse(text()).path || root.current;
            } catch (e) {}
        }
    }

    IpcHandler {
        target: "wallpaper"
        function set(path: string): void {
            root.set(path);
        }
        function next(): void {
            root.next();
        }
        function pick(): void {
            root.refresh();
            root.pickerOpen = true;
        }
    }

    Timer {
        id: prepareLock
        interval: 1500 // after the new wallpaper link is in place
        onTriggered: Quickshell.execDetached([Quickshell.env("HOME") + "/.config/fuji/system/fuji-lock", "--prepare"])
    }
}
