import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Fuji Settings → Default apps: pick an installed app or type any command
ColumnLayout {
    id: page
    spacing: 22

    readonly property var roles: [
        { key: "terminal", icon: "terminal", title: "Terminal", used: "Super+Enter", candidates: ["kitty", "alacritty", "foot", "konsole", "wezterm", "ghostty", "gnome-terminal", "xterm"] },
        { key: "files", icon: "folder", title: "File manager", used: "Super+E, \"Show in folder\"", candidates: ["dolphin", "nautilus", "thunar", "nemo", "pcmanfm-qt", "pcmanfm", "yazi"] },
        { key: "browser", icon: "public", title: "Web browser", used: "links, Spotlight searches", candidates: ["firefox", "chromium-browser", "google-chrome", "brave-browser", "zen-browser", "vivaldi", "librewolf"] },
        { key: "editor", icon: "edit_note", title: "Text editor", used: "opening text files", candidates: ["kate", "gnome-text-editor", "code", "zeditor", "micro", "nvim"] }
    ]
    property var installed: []

    Process {
        running: true
        command: ["sh", "-c", "for a in " + page.roles.map(r => r.candidates.join(" ")).join(" ") + "; do command -v $a >/dev/null && echo $a; done"]
        stdout: StdioCollector { onStreamFinished: page.installed = this.text.trim().split("\n") }
    }

    // Browser / editor also become the system default (xdg), so other apps use them too
    function applySystem(key, app) {
        const base = app.split(/\s+/)[0].replace(/-browser$/, "");
        // Links go through Fuji's opener (fuji-browser.desktop → fuji-open-url): it reads this setting,
        // opens the link in that browser and brings the browser's window / workspace to the front
        if (key === "browser")
            Quickshell.execDetached(["sh", "-c", "xdg-settings set default-web-browser fuji-browser.desktop; for m in x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml; do xdg-mime default fuji-browser.desktop $m; done"]);
        else if (key === "editor")
            Quickshell.execDetached(["sh", "-c", `d=$(ls /usr/share/applications ~/.local/share/applications 2>/dev/null | grep -im1 "${base}.*\\.desktop$"); [ -n "$d" ] && xdg-mime default "$d" text/plain`]);
    }
    function set(key, app) {
        app = app.trim();
        if (!app || Settings.apps[key] === app)
            return;
        Settings.apps[key] = app;
        Settings.save();
        applySystem(key, app);
    }

    SSection {
        resetGroup: "apps"
        title: "Apps Fuji opens for you"
        hint: "click one, or type any command (with options) in the box"
        Repeater {
            model: page.roles
            ColumnLayout {
                id: role
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 0
                SRow {
                    divider: role.index > 0
                    icon: role.modelData.icon
                    title: role.modelData.title
                    subtitle: "Used for " + role.modelData.used
                    STextBox {
                        implicitWidth: 200
                        mono: true
                        text: Settings.apps[role.modelData.key]
                        placeholder: "command"
                        onAccepted: t => page.set(role.modelData.key, t)
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    Layout.leftMargin: 62
                    Layout.rightMargin: 16
                    Layout.bottomMargin: 12
                    spacing: 6
                    Repeater {
                        model: role.modelData.candidates.filter(a => page.installed.includes(a))
                        SChip {
                            required property string modelData
                            text: modelData.replace(/-browser$/, "")
                            active: Settings.apps[role.modelData.key] === modelData
                            onClicked: page.set(role.modelData.key, modelData)
                        }
                    }
                }
            }
        }
    }
}
