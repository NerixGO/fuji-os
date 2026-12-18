import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// Fuji Settings → About Fuji: identity, fastfetch look, profile picture, accounts, system
ColumnLayout {
    id: page
    spacing: 22

    readonly property string home: Quickshell.env("HOME")
    property string brandName: "fuji"
    property string tagline: ""
    property string logoMode: "fuji"
    property bool hasPicture: true
    property int faceVersion: 0 // bumps to reload pictures after a change
    property var accounts: []
    property var facts: []
    property string fetchHtml: ""
    property string fetchLogo: "fuji"
    property string updates: ""
    property string message: ""
    // Easter egg: the rice bowl logo is hidden until you click the big FUJI title 7 times
    property bool riceUnlocked: false
    property int riceTaps: 0
    property string riceHint: ""

    // ---- Helpers ----
    function run(cmd, done) {
        const p = runner.createObject(page, { command: cmd });
        p.finished.connect((code, out, err) => {
            page.message = code === 0 ? "" : (err || out).trim();
            if (done)
                done(code, out);
            p.destroy();
        });
        p.running = true;
    }
    Component {
        id: runner
        Process {
            id: proc
            signal finished(int code, string out, string err)
            stdout: StdioCollector { id: o }
            stderr: StdioCollector { id: e }
            onExited: code => proc.finished(code, o.text, e.text)
        }
    }
    readonly property string accountsPy: home + "/.config/quickshell/scripts/accounts.py"
    readonly property string brandPy: home + "/.config/fastfetch/brand.py"

    function riceTap() {
        brandBounce.restart();
        riceReset.restart();
        if (riceUnlocked) {
            riceHint = "🍚 already unlocked: pick it under fastfetch → Logo";
            return;
        }
        riceTaps++;
        if (riceTaps >= 7) {
            riceTaps = 0;
            riceUnlocked = true;
            riceHint = "🍚 Itadakimasu! The rice bowl logo is unlocked";
            run(["python3", "-c", "import json,sys; p=sys.argv[1]; b=json.load(open(p)); b['rice']=True; json.dump(b, open(p,'w'), indent=2)", home + "/.config/fastfetch/brand.json"]);
            Quickshell.execDetached(["notify-send", "-a", "Fuji", "🍚 Itadakimasu!", "You found the secret rice bowl. It's now a fastfetch logo in Fuji Settings → About."]);
        } else if (riceTaps >= 3) {
            riceHint = (7 - riceTaps) + " more…";
        }
    }
    Timer {
        id: riceReset
        interval: 2500
        onTriggered: { page.riceTaps = 0; page.riceHint = ""; }
    }

    function loadAccounts() {
        run(["python3", accountsPy, "list"], (code, out) => { try { page.accounts = JSON.parse(out); } catch (e) {} });
    }
    function rebrand(name, tagline, logo) {
        run(["python3", brandPy, name.trim().toLowerCase() || "fuji", tagline, logo], () => page.loadFetch());
    }
    function loadFetch() {
        const cfg = home + "/.config/fastfetch/" + (fetchLogo === "angel" && hasPicture ? "config-angel.jsonc" : fetchLogo === "fuji" ? "config-fuji.jsonc" : "config.jsonc");
        run(["fastfetch", "-c", cfg, "--pipe", "false"], (code, out) => page.fetchHtml = page.ansiToHtml(out));
    }

    // fastfetch's colored output → rich text (24-bit colors, half blocks)
    function ansiToHtml(text) {
        // Nerd Font icons (private-use characters): kitty has them built in, Qt fonts don't (boxes)
        text = text.replace(/[\uDB80-\uDBFF][\uDC00-\uDFFF]/g, " ").replace(/[-]/g, " ");
        let html = "", fg = "", bg = "", bold = false, open = false;
        const esc = c => c === "&" ? "&amp;" : c === "<" ? "&lt;" : c === ">" ? "&gt;" : c === " " ? "&nbsp;" : c;
        const style = () => {
            let s = "";
            if (fg) s += "color:" + fg + ";";
            if (bg) s += "background-color:" + bg + ";";
            if (bold) s += "font-weight:bold;";
            return s;
        };
        const re = /\x1b\[([0-9;?]*)([A-Za-z])/g;
        let last = 0, m;
        const flush = chunk => {
            if (!chunk) return;
            const s = style();
            let t = "";
            for (const c of chunk) t += c === "\n" ? "<br>" : esc(c);
            html += s ? `<span style="${s}">${t}</span>` : t;
        };
        while ((m = re.exec(text)) !== null) {
            flush(text.slice(last, m.index));
            last = re.lastIndex;
            if (m[2] !== "m") continue;
            const codes = (m[1] || "0").split(";").map(Number);
            for (let i = 0; i < codes.length; i++) {
                const c = codes[i];
                if (c === 0) { fg = ""; bg = ""; bold = false; }
                else if (c === 1) bold = true;
                else if (c === 22) bold = false;
                else if (c === 39) fg = "";
                else if (c === 49) bg = "";
                else if ((c === 38 || c === 48) && codes[i + 1] === 2) {
                    const col = `rgb(${codes[i + 2]},${codes[i + 3]},${codes[i + 4]})`;
                    if (c === 38) fg = col; else bg = col;
                    i += 4;
                } else if (c >= 30 && c <= 37) fg = ["#45475a", "#f38ba8", "#a6e3a1", "#f9e2af", "#89b4fa", "#f5c2e7", "#94e2d5", "#bac2de"][c - 30];
                else if (c >= 90 && c <= 97) fg = ["#585b70", "#f38ba8", "#a6e3a1", "#f9e2af", "#89b4fa", "#f5c2e7", "#94e2d5", "#a6adc8"][c - 90];
            }
        }
        flush(text.slice(last));
        return "<div style=\"font-family:monospace; white-space:pre\">" + html + "</div>";
    }

    FileView {
        path: page.home + "/.config/fastfetch/brand.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const b = JSON.parse(text());
                page.brandName = b.name || "fuji";
                page.tagline = b.tagline || "";
                page.logoMode = b.logo || "fuji";
                page.riceUnlocked = b.rice === true;
            } catch (e) {}
        }
    }

    Component.onCompleted: {
        loadAccounts();
        loadFetch();
        run(["sh", "-c", "test -e \"$HOME/.face\""], code => page.hasPicture = code === 0);
        factsProc.running = true;
    }

    readonly property var me: accounts.find(a => a.current) || null

    // ================= Hero =================
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 160
        radius: 18
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24) }
            GradientStop { position: 1; color: Qt.rgba(Theme.accent2.r, Theme.accent2.g, Theme.accent2.b, 0.10) }
        }
        border.width: 1
        border.color: Theme.border
        RowLayout {
            anchors { fill: parent; margins: 26 }
            spacing: 24
            ClippingRectangle {
                implicitWidth: 104; implicitHeight: 104; radius: 52
                Layout.preferredWidth: 104; Layout.preferredHeight: 104; Layout.fillWidth: false
                color: Theme.surface2
                border.width: 3
                border.color: Theme.accent
                Image {
                    anchors.fill: parent
                    visible: page.hasPicture
                    source: page.hasPicture ? "file://" + page.home + "/.face?" + page.faceVersion : ""
                    sourceSize: Qt.size(208, 208)
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                }
                Icon { anchors.centerIn: parent; visible: !page.hasPicture; text: "person"; size: 52; color: Theme.subtext }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text {
                    id: brandTitle
                    Layout.fillWidth: true
                    text: page.brandName.toUpperCase()
                    fontSizeMode: Text.HorizontalFit // long names shrink to fit
                    minimumPixelSize: 20
                    elide: Text.ElideRight
                    font.family: Theme.font
                    font.pixelSize: 42
                    font.weight: Font.Black
                    font.letterSpacing: 9
                    color: Theme.accent
                    transformOrigin: Item.Left
                    SequentialAnimation on scale {
                        id: brandBounce
                        running: false
                        NumberAnimation { to: 1.08; duration: 90; easing.type: Easing.OutQuad }
                        NumberAnimation { to: 1; duration: 260; easing.type: Easing.OutBack }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: page.riceTap()
                    }
                }
                Label { Layout.fillWidth: true; text: page.tagline; font.pixelSize: 13; font.italic: true; color: Theme.subtext }
                Label {
                    Layout.fillWidth: true
                    text: (page.me ? (page.me.realName || page.me.name) : Quickshell.env("USER")) + " · Hyprland + Quickshell on Fedora"
                    font.pixelSize: 12
                    color: Theme.subtext
                }
                Label {
                    visible: page.riceHint !== ""
                    text: page.riceHint
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Theme.accent2
                }
            }
        }
    }

    // ================= fastfetch =================
    SSection {
        title: "fastfetch (ff)"
        hint: "what your terminal shows"
        SRow {
            divider: false
            icon: "terminal"
            title: "Logo"
            subtitle: page.hasPicture ? "Random picks one each time you run ff" : "Set a profile picture to use it as the logo"
            Repeater {
                model: [{ v: "random", l: "Random" }, { v: "fuji", l: "Mount Fuji" }, { v: "hat", l: "Rice bowl" }, { v: "angel", l: "Profile picture" }]
                SChip {
                    required property var modelData
                    visible: (modelData.v !== "angel" || page.hasPicture) && (modelData.v !== "hat" || page.riceUnlocked)
                    text: modelData.l
                    active: page.logoMode === modelData.v
                    onClicked: {
                        page.logoMode = modelData.v;
                        if (modelData.v !== "random")
                            page.fetchLogo = modelData.v;
                        page.rebrand(page.brandName, page.tagline, modelData.v);
                    }
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.margins: 12
            implicitHeight: fetchText.implicitHeight + 24
            radius: 12
            color: "#1e1e2e"
            clip: true
            Text {
                id: fetchText
                x: 12; y: 12
                width: parent.width - 24
                textFormat: Text.RichText
                text: page.fetchHtml
                color: "#cdd6f4"
                font.family: "monospace"
                font.pixelSize: 8
            }
            SButton {
                anchors { right: parent.right; top: parent.top; margins: 8 }
                icon: "swap_horiz"
                text: "Next logo"
                onClicked: {
                    const order = ["fuji"].concat(page.riceUnlocked ? ["hat"] : [], page.hasPicture ? ["angel"] : []);
                    page.fetchLogo = order[(order.indexOf(page.fetchLogo) + 1) % order.length];
                    page.loadFetch();
                }
            }
        }
        SRow {
            icon: "badge"
            title: "Name"
            subtitle: "The big letters in ff and here (up to 20 characters)"
            STextBox { id: nameBox; implicitWidth: 200; maximumLength: 20; text: page.brandName }
        }
        SRow {
            icon: "format_quote"
            title: "Tagline"
            STextBox { id: taglineBox; implicitWidth: 260; text: page.tagline }
            SButton { text: "Apply"; primary: true; onClicked: page.rebrand(nameBox.text, taglineBox.text, page.logoMode) }
        }
        SRow {
            icon: "open_in_new"
            title: "Run it"
            // Its own window class (fuji-ff): Hyprland floats and centers it, like this window
            SButton { text: "Open ff in a terminal"; onClicked: Settings.apps.terminal.trim().split(/\s+/)[0] === "kitty" ? Quickshell.execDetached(["sh", "-c", "kitty --class fuji-ff --title fastfetch --hold -e " + page.home + "/.config/fastfetch/ff.sh"]) : Settings.openInTerminal("sh -c '" + page.home + "/.config/fastfetch/ff.sh; read'", "1080x620") }
        }
    }

    // ================= Accounts =================
    SSection {
        title: "Accounts"
        hint: "people who can log in to this computer"

        Repeater {
            model: page.accounts
            ColumnLayout {
                id: acc
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 0
                property bool confirmDelete: false

                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 14
                    spacing: 14
                    ClippingRectangle {
                        implicitWidth: 56; implicitHeight: 56; radius: 28
                        color: Theme.surface
                        border.width: 2
                        border.color: acc.modelData.current ? Theme.accent : Theme.border
                        Image {
                            anchors.fill: parent
                            visible: acc.modelData.icon !== ""
                            source: acc.modelData.icon ? "file://" + acc.modelData.icon + "?" + page.faceVersion : ""
                            sourceSize: Qt.size(112, 112)
                            fillMode: Image.PreserveAspectCrop
                            cache: false
                        }
                        Icon { anchors.centerIn: parent; visible: acc.modelData.icon === ""; text: "person"; size: 30; color: Theme.subtext }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        RowLayout {
                            spacing: 8
                            Label { text: acc.modelData.realName || acc.modelData.name; font.pixelSize: 15; font.weight: Font.DemiBold }
                            Rectangle {
                                visible: acc.modelData.current
                                implicitWidth: youLabel.implicitWidth + 12; implicitHeight: 18; radius: 6
                                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                Label { id: youLabel; anchors.centerIn: parent; text: "you"; font.pixelSize: 10; color: Theme.accent }
                            }
                            Rectangle {
                                visible: acc.modelData.admin
                                implicitWidth: adminLabel.implicitWidth + 12; implicitHeight: 18; radius: 6
                                color: "#14ffffff"
                                Label { id: adminLabel; anchors.centerIn: parent; text: "administrator"; font.pixelSize: 10; color: Theme.subtext }
                            }
                        }
                        Label { text: acc.modelData.name + (acc.modelData.email ? " · " + acc.modelData.email : ""); font.pixelSize: 11; color: Theme.subtext }
                    }
                }
                SRow {
                    icon: "person"
                    title: "Full name"
                    STextBox {
                        implicitWidth: 220
                        text: acc.modelData.realName
                        onAccepted: t => { if (t.trim() && t !== acc.modelData.realName) page.run(["python3", page.accountsPy, "set", acc.modelData.uid, "realname", t.trim()], () => page.loadAccounts()); }
                    }
                }
                SRow {
                    icon: "mail"
                    title: "Email"
                    STextBox {
                        implicitWidth: 220
                        text: acc.modelData.email
                        placeholder: "name@example.com"
                        onAccepted: t => { if (t !== acc.modelData.email) page.run(["python3", page.accountsPy, "set", acc.modelData.uid, "email", t.trim()], () => page.loadAccounts()); }
                    }
                }
                SRow {
                    icon: "account_circle"
                    title: "Picture"
                    subtitle: acc.modelData.current ? "Also the lock screen, launcher and the fastfetch picture logo" : "Shown on the login screen"
                    SButton {
                        text: "Choose…"
                        icon: "image"
                        onClicked: page.run(["sh", "-c", "kdialog --title 'Profile picture' --getopenfilename \"$HOME/Pictures\" 'image/png image/jpeg image/webp' 2>/dev/null"], (code, out) => {
                            const file = out.trim();
                            if (code !== 0 || !file)
                                return;
                            page.run(["python3", page.accountsPy, "set", acc.modelData.uid, "icon", file], () => {
                                page.faceVersion++;
                                page.hasPicture = true;
                                page.loadAccounts();
                                if (acc.modelData.current)
                                    page.rebrand(page.brandName, page.tagline, page.logoMode);
                            });
                        })
                    }
                    SButton {
                        visible: acc.modelData.current && page.hasPicture
                        text: "Remove"
                        onClicked: page.run(["sh", "-c", "rm -f \"$HOME/.face\""], () => {
                            page.hasPicture = false;
                            page.faceVersion++;
                            page.fetchLogo = "fuji";
                            page.rebrand(page.brandName, page.tagline, page.logoMode === "angel" ? (page.riceUnlocked ? "hat" : "fuji") : page.logoMode);
                        })
                    }
                }
                SRow {
                    icon: "password"
                    title: "Password"
                    subtitle: acc.modelData.current ? "Opens a terminal to change it safely" : "Set a new password (asks for yours)"
                    SButton {
                        text: "Change password"
                        onClicked: Settings.openInTerminal(acc.modelData.current ? "passwd" : "sudo passwd " + acc.modelData.name, "760x420")
                    }
                }
                SSwitch {
                    icon: "admin_panel_settings"
                    title: "Administrator"
                    subtitle: "Can install apps and change system settings (sudo)"
                    checked: acc.modelData.admin
                    onToggled: v => page.run(["python3", page.accountsPy, "set", acc.modelData.uid, "admin", v ? "1" : "0"], () => page.loadAccounts())
                }
                SRow {
                    visible: !acc.modelData.current
                    icon: "person_remove"
                    title: "Delete this account"
                    subtitle: acc.confirmDelete ? "Its files in /home/" + acc.modelData.name + " are deleted too. Sure?" : ""
                    SButton { visible: acc.confirmDelete; text: "Cancel"; onClicked: acc.confirmDelete = false }
                    SButton {
                        danger: true
                        text: acc.confirmDelete ? "Delete" : "Delete…"
                        onClicked: {
                            if (!acc.confirmDelete) { acc.confirmDelete = true; return; }
                            page.run(["python3", page.accountsPy, "delete", acc.modelData.uid, "1"], () => page.loadAccounts());
                        }
                    }
                }
                Rectangle { visible: acc.index < page.accounts.length - 1; Layout.fillWidth: true; implicitHeight: 6; color: "#10000000" }
            }
        }

        // Add an account
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 8
            Label { text: "Add an account"; font.weight: Font.DemiBold }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                STextBox { id: newFull; implicitWidth: 180; placeholder: "Full name" }
                STextBox { id: newUser; implicitWidth: 140; placeholder: "username"; mono: true }
                RowLayout {
                    spacing: 6
                    Toggle { id: newAdmin; checked: false; onToggled: checked = !checked }
                    Label { text: "Admin"; font.pixelSize: 12; color: Theme.subtext }
                }
                Item { Layout.fillWidth: true }
                SButton {
                    primary: true
                    icon: "person_add"
                    text: "Create"
                    onClicked: {
                        const user = newUser.text.trim().toLowerCase();
                        if (!/^[a-z_][a-z0-9_-]{0,30}$/.test(user)) { page.message = "Username: small letters, digits, - and _ (start with a letter)"; return; }
                        page.run(["python3", page.accountsPy, "create", user, newFull.text.trim() || user, newAdmin.checked ? "1" : "0"], code => {
                            if (code !== 0) return;
                            page.loadAccounts();
                            // Then set its password in a terminal (asks for yours first)
                            Settings.openInTerminal("sudo passwd " + user, "760x420");
                            newUser.text = "";
                            newFull.text = "";
                        });
                    }
                }
            }
            Label { text: "After creating it, a terminal opens to set its password."; font.pixelSize: 11; color: Theme.subtext }
        }
    }

    Label {
        visible: page.message !== ""
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: page.message
        color: Theme.red
        font.pixelSize: 12
    }

    // ================= System =================
    SSection {
        title: "System"
        Repeater {
            model: page.facts
            SRow {
                required property var modelData
                required property int index
                divider: index > 0
                implicitHeight: 44
                icon: modelData.icon
                title: modelData.label
                Label { text: modelData.value; color: Theme.subtext; font.pixelSize: 12; Layout.maximumWidth: 420; elide: Text.ElideRight }
            }
        }
        SRow {
            icon: "content_copy"
            title: "Copy system info"
            subtitle: "For bug reports and forum posts"
            SButton { text: "Copy"; onClicked: Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", page.facts.map(f => f.label + ": " + f.value).join("\n")]) }
        }
        SRow {
            icon: "system_update_alt"
            title: "Updates"
            subtitle: page.updates || "Fedora packages and Flatpaks"
            SButton {
                text: "Check"
                onClicked: {
                    page.updates = "Checking…";
                    page.run(["sh", "-c", "n=$(dnf -q check-update --refresh 2>/dev/null | grep -c '^[a-zA-Z0-9]'); f=$(flatpak remote-ls --updates 2>/dev/null | wc -l); echo \"$n $f\""], (code, out) => {
                        const [n, f] = out.trim().split(" ").map(Number);
                        page.updates = (n + f) === 0 ? "Everything is up to date" : n + " package" + (n === 1 ? "" : "s") + " and " + f + " Flatpak" + (f === 1 ? "" : "s") + " can be updated";
                    });
                }
            }
            SButton {
                text: "Update now"
                primary: true
                onClicked: Settings.openInTerminal("sh -c 'sudo dnf upgrade --refresh; flatpak update -y; echo; echo Done — press Enter; read'", "1000x620")
            }
        }
    }

    Process {
        id: factsProc
        command: ["sh", "-c", `echo "laptop|Computer|$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null) $(cat /sys/class/dmi/id/product_version 2>/dev/null)"
echo "dns|Hostname|$(cat /proc/sys/kernel/hostname)"
echo "deployed_code|System|$(. /etc/os-release; echo "$PRETTY_NAME")"
echo "memory|Processor|$(grep -m1 'model name' /proc/cpuinfo | sed -E 's/.*: //; s/[0-9]+th Gen //; s/\\((R|TM)\\)//g; s/ CPU//') · $(nproc) threads"
echo "developer_board|Graphics|$(grep -h Model /proc/driver/nvidia/gpus/*/information 2>/dev/null | head -1 | sed -E 's/.*NVIDIA //') + Intel"
echo "memory_alt|Memory|$(awk '/MemTotal/{printf "%.0f GB", $2/1048576}' /proc/meminfo)"
echo "hard_drive|Disk|$(df -h / | awk 'NR==2{print $3 " used of " $2}')"
echo "terminal|Kernel|$(uname -r)"
echo "select_window|Hyprland|$(hyprctl version | awk 'NR==1{print $2}')"
echo "widgets|Quickshell|$(qs --version 2>/dev/null | awk '{print $2}')"
echo "inventory_2|Packages|$(rpm -qa | wc -l) rpm · $(flatpak list 2>/dev/null | wc -l) flatpak"
echo "schedule|Uptime|$(uptime -p | sed 's/^up //')"`]
        stdout: StdioCollector {
            onStreamFinished: page.facts = this.text.trim().split("\n").map(l => { const f = l.split("|"); return { icon: f[0], label: f[1], value: f.slice(2).join("|") }; })
        }
    }

    // ================= Maintenance =================
    SSection {
        title: "Maintenance"
        SRow {
            divider: false
            icon: "refresh"
            title: "Reload the shell"
            subtitle: "Bar, panels and this window restart"
            SButton { text: "Reload"; onClicked: Quickshell.reload(true) }
        }
        SRow {
            icon: "restart_alt"
            title: "Reload Hyprland"
            subtitle: "Re-reads hyprland.lua (your windows stay)"
            SButton { text: "Reload"; onClicked: Quickshell.execDetached(["hyprctl", "reload"]) }
        }
        SRow {
            icon: "folder_open"
            title: "Config folders"
            SButton { text: "Hyprland"; onClicked: Settings.openFolder(page.home + "/.config/hypr") }
            SButton { text: "Quickshell"; onClicked: Settings.openFolder(page.home + "/.config/quickshell") }
            SButton { text: "Fuji"; onClicked: Settings.openFolder(page.home + "/.config/fuji") }
        }
    }
}
