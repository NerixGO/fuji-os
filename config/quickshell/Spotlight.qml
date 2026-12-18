import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

// Spotlight (Alt+Space): one box for everything. Apps, open windows, Fuji Settings pages, system
// commands (lock, screenshot, night light…), your music, files in your home, a calculator, the
// web, and "Ask <agent>" for everything else (Claude via your plan, or a local model).
// Quick prefixes: "y …" YouTube, "g …" Google, "c …" ask the agent, "f …" files only;
// "c" alone, or Enter on an empty box after an answer, opens the chat window.
Scope {
    id: root

    property bool open: false
    property string query: ""
    property int selected: 0

    property bool answering: false // the agent's answer is shown (follow-ups keep the context)
    property var files: []          // file matches (fd), filled in a moment after typing

    readonly property var calcResult: calc(query)

    // "y hello" / "g hello" / "c hello" / "f report"
    readonly property var prefix: {
        const m = query.match(/^\s*(y|yt|g|c|f)(?:\s+(.*))?$/i);
        return m ? { key: m[1].toLowerCase(), rest: (m[2] || "").trim() } : null;
    }

    // ---- Things Spotlight can do besides apps ----
    readonly property string home: Quickshell.env("HOME")
    readonly property string captureSh: home + "/.config/quickshell/scripts/capture.sh"
    readonly property var commands: [
        { icon: "lock", title: "Lock screen", keys: "lock screen away", run: () => Quickshell.execDetached(["loginctl", "lock-session"]) },
        { icon: "bedtime", title: "Sleep", keys: "sleep suspend", run: () => Quickshell.execDetached(["systemctl", "suspend"]) },
        { icon: "restart_alt", title: "Restart", keys: "restart reboot", run: () => Quickshell.execDetached(["systemctl", "reboot"]) },
        { icon: "power_settings_new", title: "Shut down", keys: "shut down power off poweroff", run: () => Quickshell.execDetached(["systemctl", "poweroff"]) },
        { icon: "logout", title: "Log out", keys: "log out logout exit quit session", run: () => Hyprland.dispatch("hl.dsp.exit()") },
        { icon: "screenshot_region", title: "Screenshot of an area", keys: "screenshot capture area region snip print", run: () => Quickshell.execDetached(["sh", "-c", "sleep 0.3; " + root.captureSh + " shot area"]) },
        { icon: "screenshot_monitor", title: "Screenshot of the screen", keys: "screenshot capture screen full print", run: () => Quickshell.execDetached(["sh", "-c", "sleep 0.3; " + root.captureSh + " shot screen"]) },
        { icon: "screen_record", title: "Record the screen", keys: "record video screen recording capture", run: () => Quickshell.execDetached(["qs", "ipc", "call", "capture", "record"]) },
        { icon: "do_not_disturb_on", title: Notifs.dnd ? "Turn off Do not disturb" : "Turn on Do not disturb", keys: "do not disturb dnd silent focus notifications quiet", run: () => Notifs.setDnd(!Notifs.dnd) },
        { icon: "nightlight", title: Displays.nightMode ? "Turn off Night light" : "Turn on Night light", keys: "night light warm blue light filter", run: () => Displays.nightMode = !Displays.nightMode },
        { icon: "coffee", title: Idle.keepAwake ? "Stop keeping awake" : "Keep awake", keys: "keep awake caffeine no sleep inhibit", run: () => Idle.keepAwake = !Idle.keepAwake },
        { icon: "picture_in_picture", title: "Floating mode", keys: "floating mode float windows tiling", run: () => Quickshell.execDetached(["hyprctl", "eval", "toggleFloatMode()"]) },
        { icon: "fullscreen", title: "Max mode", keys: "max mode maximize monocle", run: () => Quickshell.execDetached(["hyprctl", "eval", "toggleMaxMode()"]) },
        { icon: "desktop_windows", title: "Show desktop", keys: "show desktop hide windows", run: () => Quickshell.execDetached(["hyprctl", "eval", "toggleShowDesktop()"]) },
        { icon: "monitoring", title: "System monitor", keys: "system monitor task manager cpu ram processes btop top", run: () => Quickshell.execDetached(["qs", "ipc", "call", "monitor", "toggle"]) },
        { icon: "wallpaper", title: "Next wallpaper", keys: "wallpaper background next change", run: () => Wallpaper.next() },
        { icon: "image", title: "Choose a wallpaper", keys: "wallpaper background pick choose", run: () => Quickshell.execDetached(["qs", "ipc", "call", "wallpaper", "pick"]) },
        { icon: "play_pause", title: "Play / pause music", keys: "play pause music song resume stop", run: () => Players.playPause() },
        { icon: "skip_next", title: "Next song", keys: "next song track skip", run: () => Players.next() },
        { icon: "mic", title: "Dictate", keys: "dictate dictation voice speech to text", run: () => Quickshell.execDetached(["qs", "ipc", "call", "dictation", "toggle"]) },
        { icon: "clear_all", title: "Clear notifications", keys: "clear notifications dismiss", run: () => Notifs.clearAll() }
    ]
    readonly property var settingsPages: [
        { id: "appearance", icon: "palette", title: "Appearance", keys: "theme accent color wallpaper font transparency glass corners dark look" },
        { id: "windows", icon: "select_window", title: "Windows", keys: "gaps border glow shadow blur dim animation speed rounding" },
        { id: "bar", icon: "top_panel_open", title: "Top bar", keys: "bar clock seconds date weather tray status icons" },
        { id: "display", icon: "desktop_windows", title: "Displays", keys: "display monitor screen resolution refresh hz scale rotation brightness night arrangement" },
        { id: "sound", icon: "volume_up", title: "Sound", keys: "sound audio volume speaker headphones microphone mic output input" },
        { id: "network", icon: "wifi", title: "Wi-Fi & network", keys: "wifi wi-fi network internet hotspot airplane dns vpn ethernet" },
        { id: "bluetooth", icon: "bluetooth", title: "Bluetooth", keys: "bluetooth pair devices headphones" },
        { id: "input", icon: "keyboard", title: "Keyboard & mouse", keys: "keyboard layout language mouse touchpad pointer speed scroll cursor caps" },
        { id: "notifications", icon: "notifications", title: "Notifications", keys: "notifications popups do not disturb mute" },
        { id: "power", icon: "battery_full", title: "Power & lock", keys: "power battery lock sleep idle awake conservation" },
        { id: "apps", icon: "apps", title: "Default apps", keys: "default apps terminal browser files editor" },
        { id: "shortcuts", icon: "keyboard_command_key", title: "Shortcuts", keys: "shortcuts keybinds hotkeys keys bindings" },
        { id: "about", icon: "info", title: "About Fuji", keys: "about fuji system version accounts user password update fastfetch" }
    ]

    function words(q) {
        return q.toLowerCase().split(/\s+/).filter(w => w);
    }
    function matches(q, hay) {
        const w = words(q);
        const h = hay.toLowerCase();
        return w.length > 0 && w.every(x => h.includes(x));
    }

    readonly property var results: {
        if (query.trim() === "")
            return [];
        const p = prefix;
        if (p && (p.key === "y" || p.key === "yt") && p.rest !== "")
            return [{ kind: "web", group: "Web", site: "youtube", title: "Search YouTube for “" + p.rest + "”", subtitle: "Opens in your browser",
                      url: "https://www.youtube.com/results?search_query=" + encodeURIComponent(p.rest) }];
        if (p && p.key === "g" && p.rest !== "")
            return [{ kind: "web", group: "Web", site: "google", title: "Search Google for “" + p.rest + "”", subtitle: "Opens in your browser",
                      url: "https://www.google.com/search?q=" + encodeURIComponent(p.rest) }];
        if (p && p.key === "c")
            return p.rest === "" ? [{ kind: "chat", group: "Ask", title: "Open chat with " + Agent.selected.label, subtitle: "Conversation window" }]
                : [{ kind: "ask", group: "Ask", text: p.rest, title: "Ask " + Agent.selected.label + ": “" + p.rest + "”", subtitle: "Enter again afterwards to continue in the chat window" }];
        if (p && p.key === "f")
            return files.map(f => ({ kind: "file", group: "Files", path: f, title: f.split("/").pop(), subtitle: f.replace(root.home, "~") }));

        const q = query.trim();
        const out = [];
        if (calcResult !== null)
            out.push({ kind: "calc", group: "Calculator", title: String(calcResult), subtitle: "Enter copies the result" });
        for (const e of Apps.search(q, 6))
            out.push({ kind: "app", group: "Apps", entry: e, title: e.name, subtitle: e.genericName || e.comment || "Application" });
        for (const t of Hyprland.toplevels.values) {
            const cls = t.wayland ? t.wayland.appId : "";
            if (out.filter(r => r.kind === "window").length < 3 && matches(q, t.title + " " + cls))
                out.push({ kind: "window", group: "Open windows", toplevel: t, title: t.title, subtitle: "Switch to this window" + (t.workspace ? " · workspace " + t.workspace.id : ""), cls: cls });
        }
        for (const c of commands)
            if (out.filter(r => r.kind === "command").length < 4 && (matches(q, c.title + " " + c.keys)))
                out.push({ kind: "command", group: "Actions", cmd: c, title: c.title, subtitle: "Action", icon: c.icon });
        for (const s of settingsPages)
            if (out.filter(r => r.kind === "setting").length < 3 && matches(q, s.title + " " + s.keys + " settings"))
                out.push({ kind: "setting", group: "Fuji Settings", page: s.id, title: s.title, subtitle: "Open in Fuji Settings", icon: s.icon });
        if (q.length >= 3)
            for (const t of MusicPlayer.searchLibrary(q).slice(0, 3))
                out.push({ kind: "song", group: "My Music", song: t, title: t.title, subtitle: [t.artist, t.folder].filter(x => x).join(" · ") });
        for (const f of files.slice(0, 4))
            out.push({ kind: "file", group: "Files", path: f, title: f.split("/").pop(), subtitle: f.replace(root.home, "~") });
        out.push({ kind: "web", group: "Web", site: "google", title: "Search Google for “" + q + "”", subtitle: "Opens in your browser  ·  or type g …",
                   url: "https://www.google.com/search?q=" + encodeURIComponent(q) });
        out.push({ kind: "ask", group: "Ask", title: "Ask " + Agent.selected.label + ": “" + q + "”",
            subtitle: Agent.selected.kind === "claude" ? Agent.selected.label + "  ·  can search the web" : "Local model  ·  private, offline" });
        return out;
    }

    // ---- Files (fd): a moment after typing stops ----
    onQueryChanged: {
        files = [];
        const p = prefix;
        const q = p && p.key === "f" ? p.rest : p ? "" : query.trim();
        if (q.length >= 2)
            fileTimer.restart();
    }
    Timer {
        id: fileTimer
        interval: 160
        onTriggered: {
            const p = root.prefix;
            const q = p && p.key === "f" ? p.rest : root.query.trim();
            fileFinder.command = ["fd", "-i", "--max-results", p && p.key === "f" ? "12" : "4", "--max-depth", "6",
                "--exclude", "go", "--exclude", "node_modules", "--exclude", "Steam", "--exclude", ".cache", "--fixed-strings", q, root.home];
            fileFinder.running = true;
        }
    }
    Process {
        id: fileFinder
        stdout: StdioCollector {
            onStreamFinished: root.files = this.text.trim().split("\n").filter(l => l)
        }
    }
    function fileIcon(path) {
        const ext = (path.split(".").pop() || "").toLowerCase();
        if (["png", "jpg", "jpeg", "webp", "gif", "svg"].includes(ext)) return "image";
        if (["mp4", "mkv", "webm", "mov", "avi"].includes(ext)) return "movie";
        if (["mp3", "flac", "ogg", "opus", "wav", "m4a"].includes(ext)) return "music_note";
        if (["pdf"].includes(ext)) return "picture_as_pdf";
        if (["zip", "tar", "gz", "xz", "7z", "rar"].includes(ext)) return "folder_zip";
        if (!path.split("/").pop().includes(".")) return "folder";
        return "description";
    }

    function toggle() {
        open = !open;
    }

    function reset() {
        query = "";
        input.text = "";
        selected = 0;
        answering = false;
        files = [];
        Agent.reset();
    }

    onOpenChanged: {
        ShellState.refreshPointer();
        if (open)
            reset();
    }

    // ---- Calculator: numbers, + - * / ^ % ( ) and sqrt sin cos tan log ln abs round floor ceil pow pi e ----
    function calc(q) {
        let e = q.trim().toLowerCase().replace(/×/g, "*").replace(/÷/g, "/");
        if (!/[0-9]/.test(e) || !/^[0-9+\-*/().,%^\sa-z]+$/.test(e))
            return null;
        const fns = { sqrt: "Math.sqrt", sin: "Math.sin", cos: "Math.cos", tan: "Math.tan", log: "Math.log10", ln: "Math.log",
            abs: "Math.abs", round: "Math.round", floor: "Math.floor", ceil: "Math.ceil", pow: "Math.pow", pi: "Math.PI", e: "Math.E" };
        const words = e.match(/[a-z]+/g) || [];
        if (words.some(w => !(w in fns)))
            return null;
        if (!/[+\-*/%^(]/.test(e) && words.length === 0)
            return null; // a plain number isn't a calculation
        if (!e.includes("("))
            e = e.replace(/,/g, "."); // decimal comma
        e = e.replace(/[a-z]+/g, w => fns[w]).replace(/\^/g, "**").replace(/(\d+(?:\.\d+)?)%/g, "($1/100)");
        try {
            const v = Function('"use strict"; return (' + e + ");")();
            if (typeof v === "number" && isFinite(v))
                return Number(v.toPrecision(12));
        } catch (err) {}
        return null;
    }

    function activate(item) {
        if (!item)
            return;
        if (item.kind === "ask") {
            ask(item.text || query.trim());
            return;
        }
        open = false;
        if (item.kind === "app")
            Apps.launch(item.entry);
        else if (item.kind === "calc")
            Quickshell.execDetached(["wl-copy", item.title]);
        else if (item.kind === "web")
            openInBrowser(item.url);
        else if (item.kind === "chat")
            ShellState.openChat();
        else if (item.kind === "window")
            ShellState.focusWindow(item.toplevel.address);
        else if (item.kind === "command")
            item.cmd.run();
        else if (item.kind === "setting")
            Quickshell.execDetached(["qs", "ipc", "call", "settings", "open", item.page]);
        else if (item.kind === "song")
            MusicPlayer.playSongs(item.song.title, [item.song], 0);
        else if (item.kind === "file")
            Quickshell.execDetached(["xdg-open", item.path]);
    }

    // New tab in the browser (reuses the running one), then bring its window to the front
    function openInBrowser(url) {
        const b = Settings.apps.browser || "firefox";
        Quickshell.execDetached(b.includes("firefox") ? [b, "--new-tab", url] : ["xdg-open", url]);
        focusBrowser.restart();
    }

    Timer {
        id: focusBrowser
        interval: 400
        onTriggered: {
            const key = (Settings.apps.browser || "firefox").split(/[-\s]/)[0];
            const w = Hyprland.toplevels.values.find(t => t.wayland && t.wayland.appId.toLowerCase().includes(key));
            if (w)
                ShellState.focusWindow(w.address);
        }
    }

    function ask(q) {
        if (q === "")
            return;
        answering = true;
        input.text = "";
        Agent.ask(q);
    }

    GlobalShortcut {
        name: "spotlight"
        description: "Spotlight: apps, windows, settings, actions, files, math, ask Claude"
        onPressed: root.toggle()
    }

    IpcHandler {
        target: "spotlight"
        function toggle(): void {
            root.toggle();
        }
        function search(text: string): void {
            root.open = true;
            input.text = text;
        }
    }

    PanelWindow {
        id: window
        GrabWhileOpen { on: root.open; windows: [window]; onOutsideClick: root.open = false }

        visible: root.open
        screen: {
            const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === name)
                    return Quickshell.screens[i];
            return null;
        }
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "spotlight"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        onVisibleChanged: if (visible) input.forceActiveFocus()

        MouseArea {
            anchors.fill: parent
            onClicked: root.open = false
        }

        Rectangle {
            id: card

            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(window.height * 0.18) + (root.open ? 0 : -14)
            width: Math.min(780, window.width - 40)
            height: col.implicitHeight + 24
            radius: 26
            color: Qt.rgba(0.085, 0.085, 0.13, Math.max(0.92, Settings.theme.panelOpacity))
            border.color: Theme.border
            border.width: 1
            opacity: root.open ? 1 : 0
            scale: root.open ? 1 : 0.97
            Behavior on opacity { NumberAnimation { duration: 110 } }
            Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuart } }
            Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutQuart } }
            Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.OutQuart } }

            // Accent glow along the top edge
            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 40; rightMargin: 40 }
                height: 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 0.3; color: Qt.alpha(Theme.accent, 0.8) }
                    GradientStop { position: 0.7; color: Qt.alpha(Theme.accent2, 0.8) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }

            MouseArea {
                anchors.fill: parent
            }

            ColumnLayout {
                id: col

                x: 12
                y: 12
                width: parent.width - 24
                spacing: 6

                // ---- Input ----
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    implicitHeight: 60
                    spacing: 14

                    Item {
                        implicitWidth: 34
                        implicitHeight: 34
                        FujiLogo { anchors.fill: parent; size: 34; badge: true; visible: !root.answering }
                        Rectangle {
                            visible: root.answering
                            anchors.fill: parent
                            radius: 10
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: Theme.accent }
                                GradientStop { position: 1; color: Theme.accent2 }
                            }
                            Icon { anchors.centerIn: parent; text: "auto_awesome"; size: 20; fill: true; color: Theme.accentText }
                        }
                    }

                    TextInput {
                        id: input

                        Layout.fillWidth: true
                        font.family: Theme.font
                        font.pixelSize: 22
                        color: Theme.text
                        selectionColor: Qt.alpha(Theme.accent, 0.4)
                        clip: true
                        onTextChanged: {
                            if (!root.answering) {
                                root.query = text;
                                root.selected = 0;
                            }
                        }

                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Escape) {
                                if (root.answering) {
                                    root.reset();
                                } else if (input.text !== "") {
                                    input.text = "";
                                } else {
                                    root.open = false;
                                }
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                if (root.answering && input.text.trim() === "") {
                                    root.open = false; // keep the conversation, continue in the chat window
                                    ShellState.openChat();
                                } else if (root.answering)
                                    root.ask(input.text.trim());
                                else if (root.query.trim() === "" && Apps.recentEntries.length)
                                    root.activate({ kind: "app", entry: Apps.recentEntries[0] });
                                else
                                    root.activate(root.results[root.selected]);
                            } else if ((event.key === Qt.Key_Down || (event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))) && !root.answering) {
                                root.selected = Math.min(root.selected + 1, root.results.length - 1);
                            } else if ((event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) && !root.answering) {
                                root.selected = Math.max(root.selected - 1, 0);
                            } else if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier) && root.answering && input.selectedText === "") {
                                Quickshell.execDetached(["wl-copy", Agent.answer]);
                            } else {
                                return;
                            }
                            event.accepted = true;
                        }

                        Label {
                            visible: input.text === ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.answering ? "Ask a follow-up… (Enter on empty: open chat)" : "Search apps, windows, settings, files, music…"
                            color: Theme.subtext
                            font.pixelSize: 22
                            font.weight: Font.Normal
                        }
                    }

                    Label {
                        visible: root.calcResult !== null && !root.answering
                        text: "= " + root.calcResult
                        color: Theme.accent2
                        font.pixelSize: 22
                        font.weight: Font.DemiBold
                    }
                }

                // ---- Results ----
                Rectangle {
                    visible: !root.answering && root.results.length > 0
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Theme.border
                }

                Flickable {
                    id: resultsView
                    visible: !root.answering && root.results.length > 0
                    Layout.fillWidth: true
                    implicitHeight: Math.min(resultsCol.implicitHeight, Math.round(window.height * 0.52))
                    contentHeight: resultsCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    // Keep the selected row in view while moving with the keys
                    function ensureVisible(item) {
                        if (!item) return;
                        const p = item.mapToItem(resultsCol, 0, 0);
                        if (p.y < contentY)
                            contentY = p.y;
                        else if (p.y + item.height > contentY + height)
                            contentY = p.y + item.height - height;
                    }

                    ColumnLayout {
                        id: resultsCol
                        width: resultsView.width
                        spacing: 2

                        Repeater {
                            model: root.answering ? [] : root.results

                            delegate: ColumnLayout {
                                id: row

                                required property var modelData
                                required property int index
                                readonly property bool isSelected: index === root.selected
                                readonly property bool firstOfGroup: index === 0 || root.results[index - 1].group !== modelData.group
                                onIsSelectedChanged: if (isSelected) resultsView.ensureVisible(rowRect)

                                Layout.fillWidth: true
                                spacing: 2

                                // Group heading
                                Label {
                                    visible: row.firstOfGroup
                                    Layout.leftMargin: 14
                                    Layout.topMargin: row.index === 0 ? 4 : 8
                                    text: row.modelData.group || ""
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    font.letterSpacing: 1.2
                                    font.capitalization: Font.AllUppercase
                                    color: Theme.subtext
                                }

                                Rectangle {
                                    id: rowRect
                                    Layout.fillWidth: true
                                    implicitHeight: 54
                                    radius: 14
                                    color: row.isSelected ? Qt.alpha(Theme.accent, 0.15) : rowArea.containsMouse ? Theme.hover : "transparent"
                                    border.color: row.isSelected ? Qt.alpha(Theme.accent, 0.35) : "transparent"
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: 90 } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 14
                                        spacing: 12

                                        Item {
                                            implicitWidth: 38
                                            implicitHeight: 38

                                            IconImage {
                                                visible: row.modelData.kind === "app" || row.modelData.kind === "window"
                                                anchors.fill: parent
                                                asynchronous: true
                                                source: row.modelData.kind === "app" ? Apps.iconOf(row.modelData.entry)
                                                    : row.modelData.kind === "window" ? Apps.icon(row.modelData.cls ? (DesktopEntries.heuristicLookup(row.modelData.cls) || { icon: row.modelData.cls }).icon : "") : ""
                                            }

                                            Rectangle {
                                                visible: row.modelData.kind !== "app" && row.modelData.kind !== "window"
                                                anchors.fill: parent
                                                radius: 11
                                                color: row.modelData.kind === "command" || row.modelData.kind === "setting" || row.modelData.kind === "file" || row.modelData.kind === "song"
                                                    ? Qt.alpha(Theme.accent, 0.16) : "transparent"
                                                gradient: row.modelData.kind === "command" || row.modelData.kind === "setting" || row.modelData.kind === "file" || row.modelData.kind === "song" ? null : tileGrad
                                                Gradient {
                                                    id: tileGrad
                                                    orientation: Gradient.Horizontal
                                                    GradientStop { position: 0; color: row.modelData.site === "youtube" ? "#ff3d3d" : row.modelData.site === "google" ? "#4285f4" : Theme.accent }
                                                    GradientStop { position: 1; color: row.modelData.site === "youtube" ? "#cc0000" : row.modelData.site === "google" ? "#34a853" : Theme.accent2 }
                                                }

                                                Icon {
                                                    anchors.centerIn: parent
                                                    text: row.modelData.kind === "ask" ? "auto_awesome" : row.modelData.kind === "chat" ? "forum"
                                                        : row.modelData.kind === "command" || row.modelData.kind === "setting" ? row.modelData.icon
                                                        : row.modelData.kind === "file" ? root.fileIcon(row.modelData.path)
                                                        : row.modelData.kind === "song" ? "music_note"
                                                        : row.modelData.site === "youtube" ? "play_arrow" : row.modelData.site === "google" ? "travel_explore" : "calculate"
                                                    size: 19
                                                    fill: true
                                                    color: row.modelData.kind === "command" || row.modelData.kind === "setting" || row.modelData.kind === "file" || row.modelData.kind === "song" ? Theme.accent
                                                        : row.modelData.kind === "calc" || row.modelData.kind === "ask" || row.modelData.kind === "chat" ? Theme.accentText : "#ffffff"
                                                }
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Label {
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                                text: row.modelData.title
                                                font.pixelSize: 14
                                                font.weight: row.modelData.kind === "calc" ? Font.Bold : Font.Medium
                                                color: row.isSelected ? Theme.accent : Theme.text
                                            }
                                            Label {
                                                Layout.fillWidth: true
                                                elide: Text.ElideMiddle
                                                text: row.modelData.subtitle
                                                font.pixelSize: 11
                                                font.weight: Font.Normal
                                                color: Theme.subtext
                                            }
                                        }

                                        Rectangle {
                                            visible: row.isSelected
                                            implicitWidth: 24
                                            implicitHeight: 20
                                            radius: 6
                                            color: "#14ffffff"
                                            Label { anchors.centerIn: parent; text: "↵"; font.pixelSize: 12; color: Theme.subtext }
                                        }
                                    }

                                    MouseArea {
                                        id: rowArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onPositionChanged: root.selected = row.index
                                        onClicked: root.activate(row.modelData)
                                    }
                                }
                            }
                        }
                    }
                }

                // ---- Empty box: recent + favorites + what you can type ----
                ColumnLayout {
                    visible: !root.answering && root.query.trim() === ""
                    Layout.fillWidth: true
                    Layout.leftMargin: 10
                    Layout.rightMargin: 10
                    Layout.bottomMargin: 4
                    spacing: 12

                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }

                    Label {
                        visible: Apps.recentEntries.length > 0 || Apps.favorites.length > 0
                        text: Apps.recentEntries.length > 0 ? "RECENT" : "FAVORITES"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.2
                        color: Theme.subtext
                    }
                    RowLayout {
                        spacing: 6
                        Repeater {
                            model: (Apps.recentEntries.length > 0 ? Apps.recentEntries : Apps.inCategory("Favorites")).slice(0, 8)
                            delegate: Rectangle {
                                id: fav
                                required property var modelData
                                required property int index
                                implicitWidth: 80
                                implicitHeight: 78
                                radius: 16
                                color: favArea.containsMouse ? Theme.hover : "#06ffffff"
                                scale: favArea.pressed ? 0.94 : 1
                                Behavior on scale { NumberAnimation { duration: 90 } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    IconImage { Layout.alignment: Qt.AlignHCenter; implicitSize: 36; asynchronous: true; source: Apps.iconOf(fav.modelData) }
                                    Label {
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.maximumWidth: 72
                                        elide: Text.ElideRight
                                        text: fav.modelData.name
                                        font.pixelSize: 10
                                    }
                                }
                                MouseArea {
                                    id: favArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.open = false;
                                        Apps.launch(fav.modelData);
                                    }
                                }
                            }
                        }
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: [
                                { key: "y", label: "YouTube", color: "#ff3d3d" },
                                { key: "g", label: "Google", color: "#4285f4" },
                                { key: "c", label: "Ask " + Agent.selected.label, color: Theme.accent },
                                { key: "f", label: "Files", color: Theme.yellow },
                                { key: "2+2", label: "Calculator", color: Theme.accent2 },
                                { key: "lock", label: "Actions", color: Theme.accent2 }
                            ]
                            delegate: BarButton {
                                id: hint
                                required property var modelData
                                implicitHeight: 28
                                color: Qt.alpha(Theme.text, 0.05)
                                onClicked: {
                                    input.text = modelData.key === "2+2" || modelData.key === "lock" ? "" : modelData.key + " ";
                                    input.forceActiveFocus();
                                }
                                Rectangle {
                                    implicitWidth: keyLabel.implicitWidth + 10
                                    implicitHeight: 18
                                    radius: 5
                                    color: Qt.alpha(hint.modelData.color, 0.25)
                                    Label { id: keyLabel; anchors.centerIn: parent; text: hint.modelData.key; font.pixelSize: 11; font.weight: Font.Bold; color: hint.modelData.color }
                                }
                                Label { text: hint.modelData.label; font.pixelSize: 11; color: Theme.subtext }
                            }
                        }
                    }
                }

                // ---- The agent's answer ----
                Rectangle {
                    visible: root.answering
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Theme.border
                }

                ColumnLayout {
                    visible: root.answering
                    Layout.fillWidth: true
                    Layout.leftMargin: 12
                    Layout.rightMargin: 12
                    Layout.topMargin: 4
                    spacing: 8

                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: Agent.question
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.subtext
                    }

                    Flickable {
                        id: answerView

                        Layout.fillWidth: true
                        implicitHeight: Math.min(answerText.implicitHeight, Math.round(window.height * 0.5))
                        contentHeight: answerText.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        // Follow the text while it streams in
                        onContentHeightChanged: if (Agent.busy && contentHeight > height) contentY = contentHeight - height

                        Text {
                            id: answerText
                            width: answerView.width
                            text: Agent.answer
                            textFormat: Text.MarkdownText
                            wrapMode: Text.Wrap
                            color: Theme.text
                            linkColor: Theme.accent
                            font.family: Theme.font
                            font.pixelSize: 14
                            lineHeight: 1.15
                            onLinkActivated: link => Qt.openUrlExternally(link)
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 4
                        spacing: 8

                        Icon {
                            visible: Agent.busy
                            text: "progress_activity"
                            size: 16
                            color: Theme.accent
                            RotationAnimation on rotation {
                                running: Agent.busy
                                from: 0
                                to: 360
                                duration: 900
                                loops: Animation.Infinite
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            text: Agent.status !== "" ? Agent.status : Agent.busy ? "Writing…" : "Type + Enter: follow-up  ·  Enter: open chat window  ·  Ctrl+C: copy  ·  Esc: new search"
                            font.pixelSize: 11
                            color: Theme.subtext
                        }
                    }
                }

                // ---- Footer: keys ----
                RowLayout {
                    visible: !root.answering
                    Layout.fillWidth: true
                    Layout.leftMargin: 10
                    Layout.rightMargin: 10
                    Layout.topMargin: 2
                    spacing: 14
                    Label {
                        Layout.fillWidth: true
                        text: root.query.trim() === "" ? "Fuji Spotlight" : root.results.length + " results"
                        font.pixelSize: 10
                        color: Theme.subtext
                    }
                    Repeater {
                        model: [["↵", "open"], ["↑↓ Tab", "move"], ["Esc", "close"]]
                        RowLayout {
                            required property var modelData
                            spacing: 5
                            Rectangle {
                                implicitWidth: kt.implicitWidth + 10
                                implicitHeight: 18
                                radius: 5
                                color: "#12ffffff"
                                Label { id: kt; anchors.centerIn: parent; text: modelData[0]; font.pixelSize: 9; font.weight: Font.DemiBold }
                            }
                            Label { text: modelData[1]; font.pixelSize: 10; color: Theme.subtext }
                        }
                    }
                }
            }
        }
    }
}
