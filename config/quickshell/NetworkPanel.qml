import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking

// The bar's Network panel, kept simple: one column.
//   your connection (+ speed test) · switches (Wi-Fi, each VPN service) · share Wi-Fi (QR) ·
//   Wi-Fi networks · more (DNS, hidden network)
// Data: nmcli; helpers in scripts/: speedtest.py, vpns.py, wifiqr.py
ColumnLayout {
    id: root

    property bool active: false

    // ================= Data =================
    readonly property var devs: Networking.devices.values
    readonly property var wifiDev: devs.find(d => d.type === DeviceType.Wifi) || null
    readonly property bool cable: devs.some(d => d.type === DeviceType.Wired && d.connected)

    property var nets: []            // [{ name, signal, security, inUse, saved }] strongest first
    property string ip: ""
    property string band: ""
    readonly property var current: nets.find(n => n.inUse) || null
    readonly property var others: nets.filter(n => !n.inUse)
    readonly property bool online: cable || current !== null

    property string connecting: ""   // network being joined
    property string askFor: ""       // network asking for a password
    property string error: ""
    property bool more: false

    function bars(n) {
        return n.signal > 75 ? "wifi" : n.signal > 50 ? "network_wifi_3_bar" : n.signal > 25 ? "network_wifi_2_bar" : "network_wifi_1_bar";
    }
    function locked(n) {
        return n.security !== "" && n.security !== "--";
    }
    function run(args) {
        error = "";
        act.command = args;
        act.running = true;
    }
    function join(n, password) {
        if (!password && !n.saved && locked(n)) {
            askFor = askFor === n.name ? "" : n.name;
            return;
        }
        askFor = "";
        connecting = n.name;
        run(["nmcli", "device", "wifi", "connect", n.name].concat(password ? ["password", password] : []));
    }

    onActiveChanged: {
        if (active) {
            Quickshell.execDetached(["nmcli", "device", "wifi", "rescan"]);
            load.running = true;
            vpnLoad.running = true;
        } else {
            askFor = "";
            error = "";
            if (switching === "")
                more = false;
            closeShare();
        }
    }
    Timer {
        running: root.active
        interval: 4000
        repeat: true
        onTriggered: {
            if (!load.running)
                load.running = true;
            if (!vpnLoad.running)
                vpnLoad.running = true;
        }
    }

    Process {
        id: load
        command: ["sh", "-c", `
            nmcli -t -f TYPE,NAME con show | grep '^802-11-wireless:' | sed 's/^802-11-wireless:/SAVED|/'
            nmcli -t -f IN-USE,SIGNAL,SECURITY,FREQ,SSID dev wifi list --rescan no | sed 's/^/NET|/'
            d=$(nmcli -t -f DEVICE,STATE dev | grep ':connected$' | cut -d: -f1 | grep -v -e '^lo$' -e tailscale | head -1)
            [ -n "$d" ] && echo "IP|$(nmcli -g IP4.ADDRESS dev show "$d" | head -1)"
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                const saved = [], found = {};
                let ip = "", band = "";
                for (const line of this.text.trim().split("\n")) {
                    if (line.startsWith("SAVED|")) {
                        saved.push(line.slice(6));
                    } else if (line.startsWith("IP|")) {
                        ip = line.slice(3).split("/")[0];
                    } else if (line.startsWith("NET|")) {
                        // IN-USE:SIGNAL:SECURITY:FREQ:SSID (nmcli writes ':' inside the SSID as '\:')
                        const p = line.slice(4).split(":");
                        const name = p.slice(4).join(":").replace(/\\:/g, ":");
                        const n = { name, inUse: p[0] === "*", signal: parseInt(p[1]) || 0, security: p[2], freq: parseInt(p[3]) || 0 };
                        if (name && (!found[name] || n.inUse || (!found[name].inUse && n.signal > found[name].signal)))
                            found[name] = n;
                        if (n.inUse)
                            band = n.freq >= 5900 ? "6 GHz" : n.freq >= 5000 ? "5 GHz" : "2.4 GHz";
                    }
                }
                root.nets = Object.values(found).map(n => Object.assign(n, { saved: saved.includes(n.name) }))
                    .sort((a, b) => (b.inUse - a.inUse) || (b.saved - a.saved) || (b.signal - a.signal));
                root.ip = ip;
                root.band = band;
            }
        }
    }
    Process {
        id: act
        stderr: StdioCollector {
            onStreamFinished: {
                const msg = this.text.trim();
                if (msg === "")
                    return;
                root.error = msg.replace(/^Error: /, "");
                if (/secrets|password/i.test(msg) && root.connecting !== "")
                    root.askFor = root.connecting;
            }
        }
        onExited: {
            root.connecting = "";
            load.running = true;
        }
    }

    // ---- VPN-like services (vpns.py: NetworkManager VPN / WireGuard, Tailscale, Mullvad, WARP, ZeroTier) ----
    readonly property string scripts: Quickshell.env("HOME") + "/.config/quickshell/scripts/"
    property var services: []
    property string switching: ""
    Process {
        id: vpnLoad
        command: ["python3", root.scripts + "vpns.py", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.services = JSON.parse(this.text);
                } catch (e) {}
            }
        }
    }
    Process {
        id: vpnSwitch
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(this.text);
                    if (r.error)
                        root.error = r.error;
                } catch (e) {}
            }
        }
        onExited: {
            root.switching = "";
            vpnLoad.running = true;
            // some services ask for the admin password once; that window closes the panel: open it again
            if (ShellState.openPanel !== "network")
                ShellState.togglePanel("network");
        }
    }

    // ---- Speed test (speedtest.py) ----
    property string phase: ""        // "" ping download upload done error
    property real ping: -1
    property real down: -1
    property real up: -1
    readonly property bool testing: ["ping", "download", "upload"].includes(phase)
    Process {
        id: speed
        command: ["python3", root.scripts + "speedtest.py"]
        stdout: SplitParser {
            onRead: line => {
                let e;
                try {
                    e = JSON.parse(line);
                } catch (err) {
                    return;
                }
                if (e.phase === "ping") {
                    root.ping = e.ms;
                    root.phase = "download";
                } else if (e.phase === "download") {
                    root.down = e.mbps;
                    if (e.done)
                        root.phase = "upload";
                } else if (e.phase === "upload") {
                    root.up = e.mbps;
                } else if (e.phase === "finished") {
                    root.phase = "done";
                } else if (e.phase === "error") {
                    root.phase = "error";
                }
            }
        }
        onExited: if (root.testing) root.phase = root.down > 0 ? "done" : "error"
    }

    // ---- Share Wi-Fi (wifiqr.py), only after your password ----
    // The password is asked right here in the panel (no system window, so the panel stays open)
    // and checked by unix_chkpwd, the same helper the lock screen uses.
    property string shared: ""       // network being shared
    property bool unlocked: false    // password given for this share
    property var qr: null
    property string qrNote: ""
    property bool reveal: false
    function share() {
        if (!current)
            return;
        if (shared !== "") {
            closeShare();
            return;
        }
        shared = current.name;
        unlocked = false;
        qr = null;
        qrNote = "";
        reveal = false;
    }
    function unlock(password) {
        if (password === "" || check.running)
            return;
        qrNote = "Checking…";
        check.pending = password;
        check.running = true;
    }
    function closeShare() {
        shared = "";
        unlocked = false;
        qr = null;
        Quickshell.execDetached(["rm", "-f", (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/fuji-wifi-qr.png"]);
    }
    Process {
        id: check
        property string pending: ""
        command: ["/usr/sbin/unix_chkpwd", Quickshell.env("USER"), "nullok"]
        stdinEnabled: true
        onStarted: {
            write(pending + "\0");
            pending = "";
            stdinEnabled = false; // close stdin
        }
        onExited: code => {
            stdinEnabled = true;
            if (code !== 0) {
                root.qrNote = "Wrong password";
                return;
            }
            root.unlocked = true;
            root.qrNote = "Making the code…";
            makeQr.command = ["python3", root.scripts + "wifiqr.py", root.shared];
            makeQr.running = true;
        }
    }
    Process {
        id: makeQr
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(this.text);
                    if (r.error)
                        root.qrNote = r.error;
                    else
                        root.qr = r;
                } catch (e) {
                    root.qrNote = "Couldn't make the code";
                }
            }
        }
    }

    // ---- DNS ----
    property string dns: ""          // auto / cloudflare / google / custom
    readonly property var dnsChoices: [
        { id: "auto", label: "Automatic", v4: "", v6: "" },
        { id: "cloudflare", label: "Cloudflare", v4: "1.1.1.1 1.0.0.1", v6: "2606:4700:4700::1111 2606:4700:4700::1001" },
        { id: "google", label: "Google", v4: "8.8.8.8 8.8.4.4", v6: "2001:4860:4860::8888 2001:4860:4860::8844" }
    ]
    function setDns(v4, v6) {
        dnsSet.command = ["sh", "-c", `
            nmcli -t -f NAME,DEVICE,TYPE con show --active | grep -E ':(802-11-wireless|802-3-ethernet)$' |
            while IFS=: read -r name dev type; do
                if [ -z "$1" ]; then
                    nmcli con mod "$name" ipv4.ignore-auto-dns no ipv4.dns "" ipv6.ignore-auto-dns no ipv6.dns ""
                else
                    nmcli con mod "$name" ipv4.ignore-auto-dns yes ipv4.dns "$1" ipv6.ignore-auto-dns yes ipv6.dns "$2"
                fi && nmcli dev reapply "$dev" >/dev/null
            done`, "sh", v4, v6];
        dnsSet.running = true;
    }
    Process { id: dnsSet; onExited: dnsGet.running = true }
    Process {
        id: dnsGet
        running: root.more
        command: ["sh", "-c", "c=$(nmcli -t -f NAME,TYPE con show --active | grep -E ':(802-11-wireless|802-3-ethernet)$' | head -1 | cut -d: -f1); [ -n \"$c\" ] && echo \"$(nmcli -g ipv4.ignore-auto-dns con show \"$c\")|$(nmcli -g ipv4.dns con show \"$c\")\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const [manual, servers] = this.text.trim().split("|");
                const s = (servers || "").replace(/,/g, " ").trim();
                root.dns = manual !== "yes" && s === "" ? "auto" : s === "1.1.1.1 1.0.0.1" ? "cloudflare" : s === "8.8.8.8 8.8.4.4" ? "google" : "custom";
            }
        }
    }

    Layout.fillWidth: true
    spacing: 10

    // ================= Header =================
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label { Layout.fillWidth: true; text: "Network"; font.pixelSize: 16; font.weight: Font.Bold }
            Label { Layout.fillWidth: true; text: root.online ? "Online" : "Offline"; font.pixelSize: 11; color: root.online ? Theme.subtext : Theme.red }
        }
        BarButton {
            implicitWidth: 30
            implicitHeight: 30
            radius: 15
            color: Qt.rgba(1, 1, 1, 0.06)
            hoverColor: Qt.rgba(1, 1, 1, 0.12)
            onClicked: {
                ShellState.openPanel = "";
                Quickshell.execDetached(["qs", "ipc", "call", "settings", "open", "network"]);
            }
            Icon { text: "settings"; size: 16; color: Theme.subtext }
        }
    }

    // ================= Your connection =================
    RowLayout {
        Layout.fillWidth: true
        spacing: 12
        Rectangle {
            implicitWidth: 40
            implicitHeight: 40
            radius: 20
            color: root.online ? Qt.alpha(Theme.accent, 0.18) : Qt.rgba(1, 1, 1, 0.07)
            Icon { anchors.centerIn: parent; text: root.cable ? "lan" : root.current ? root.bars(root.current) : "signal_wifi_off"; size: 20; fill: true; color: root.online ? Theme.accent : Theme.subtext }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.cable ? "Ethernet" : root.current ? root.current.name : "Not connected"
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }
            Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: [root.ip, !root.cable && root.current ? root.band : ""].filter(x => x).join("  ·  ") || (root.online ? "Connected" : "")
                font.pixelSize: 11
                color: Theme.subtext
            }
        }
    }
    RowLayout { // speed
        visible: root.online
        Layout.fillWidth: true
        Layout.leftMargin: 52
        spacing: 12
        Label {
            Layout.fillWidth: true
            text: root.phase === "" ? "Speed not tested"
                : root.phase === "error" ? "Speed test failed"
                : "↓ " + (root.down < 0 ? "–" : Math.round(root.down)) + "   ↑ " + (root.up < 0 ? "–" : Math.round(root.up)) + " Mbps" + (root.ping < 0 ? "" : "   ·   " + Math.round(root.ping) + " ms")
            font.pixelSize: 12
            color: root.phase === "error" ? Theme.red : root.phase === "" ? Theme.subtext : Theme.text
        }
        BarButton {
            implicitHeight: 26
            implicitWidth: testLabel.implicitWidth + 22
            radius: 13
            color: Qt.rgba(1, 1, 1, 0.07)
            hoverColor: Qt.rgba(1, 1, 1, 0.13)
            onClicked: {
                if (root.testing)
                    return;
                root.ping = root.down = root.up = -1;
                root.phase = "ping";
                speed.running = true;
            }
            Label {
                id: testLabel
                text: root.testing ? "Testing…" : "Test speed"
                font.pixelSize: 11
                color: root.testing ? Theme.subtext : Theme.text
            }
        }
    }

    Line {}

    // ================= Switches =================
    SwitchRow {
        visible: root.wifiDev !== null
        icon: "wifi"
        title: "Wi-Fi"
        note: !Networking.wifiEnabled ? "Off" : root.current ? (root.cable ? "Backup: " : "") + root.current.name : "On"
        checked: Networking.wifiEnabled
        onFlip: Networking.wifiEnabled = !Networking.wifiEnabled
    }
    Line { visible: Networking.wifiEnabled && root.wifiDev !== null }

    // ================= Wi-Fi networks =================
    RowLayout {
        visible: Networking.wifiEnabled && root.wifiDev !== null
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: "Wi-Fi networks"; font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.subtext }
        BarButton {
            implicitWidth: 26
            implicitHeight: 26
            radius: 13
            onClicked: Quickshell.execDetached(["nmcli", "device", "wifi", "rescan"])
            Icon { text: "refresh"; size: 15; color: Theme.subtext }
        }
    }
    Flickable {
        id: list
        visible: Networking.wifiEnabled && root.wifiDev !== null
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(listCol.implicitHeight, 260)
        contentHeight: listCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: listCol.implicitHeight > list.height ? QQC.ScrollBar.AsNeeded : QQC.ScrollBar.AlwaysOff }
        ColumnLayout {
            id: listCol
            width: list.width - (listCol.implicitHeight > list.height ? 10 : 0)
            spacing: 2
            Label {
                visible: root.nets.length === 0
                text: "Looking for networks…"
                font.pixelSize: 11
                color: Theme.subtext
            }
            Repeater {
                model: root.nets
                delegate: ColumnLayout {
                    id: net
                    required property var modelData
                    property bool forgetAsk: false
                    Layout.fillWidth: true
                    spacing: 4
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: 10
                        color: net.modelData.inUse ? Qt.alpha(Theme.accent, 0.1) : netHover.hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
                        HoverHandler { id: netHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: net.modelData.inUse ? Qt.ArrowCursor : Qt.PointingHandCursor
                            onClicked: if (!net.modelData.inUse) root.join(net.modelData, "")
                        }
                        RowLayout {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
                            spacing: 10
                            Icon { text: root.bars(net.modelData); size: 17; fill: true; color: net.modelData.inUse ? Theme.accent : Theme.subtext }
                            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: net.modelData.name; font.pixelSize: 12; font.weight: net.modelData.inUse ? Font.DemiBold : Font.Normal }
                            Label {
                                visible: !netHover.hovered || net.modelData.inUse
                                text: root.connecting === net.modelData.name ? "joining…" : net.modelData.inUse ? "connected" : net.modelData.saved ? "saved" : ""
                                font.pixelSize: 10
                                color: net.modelData.inUse || root.connecting === net.modelData.name ? Theme.accent : Theme.subtext
                            }
                            Icon { visible: root.locked(net.modelData) && !net.modelData.inUse; text: "lock"; size: 12; color: Theme.subtext }
                            BarButton { // disconnect
                                visible: net.modelData.inUse && root.wifiDev !== null
                                implicitWidth: 24
                                implicitHeight: 24
                                radius: 12
                                hoverColor: Qt.alpha(Theme.red, 0.2)
                                onClicked: root.run(["nmcli", "device", "disconnect", root.wifiDev.name])
                                Icon { text: "link_off"; size: 13; color: Theme.subtext }
                            }
                            BarButton { // forget: first click asks, second forgets
                                visible: net.modelData.saved && !net.modelData.inUse && (netHover.hovered || net.forgetAsk)
                                implicitHeight: 24
                                implicitWidth: net.forgetAsk ? fRow.implicitWidth + 16 : 24
                                radius: 12
                                color: net.forgetAsk ? Qt.alpha(Theme.red, 0.22) : "transparent"
                                hoverColor: Qt.alpha(Theme.red, 0.2)
                                onClicked: {
                                    if (net.forgetAsk) {
                                        net.forgetAsk = false;
                                        root.run(["nmcli", "connection", "delete", "id", net.modelData.name]);
                                    } else {
                                        net.forgetAsk = true;
                                        fReset.restart();
                                    }
                                }
                                Timer { id: fReset; interval: 3000; onTriggered: net.forgetAsk = false }
                                RowLayout {
                                    id: fRow
                                    spacing: 3
                                    Icon { text: "delete"; size: 13; color: net.forgetAsk ? Theme.red : Theme.subtext }
                                    Label { visible: net.forgetAsk; text: "Forget?"; font.pixelSize: 10; font.weight: Font.Bold; color: Theme.red }
                                }
                            }
                        }
                    }
                    RowLayout { // password, right under the network
                        visible: root.askFor === net.modelData.name
                        Layout.fillWidth: true
                        Layout.leftMargin: 34
                        Layout.bottomMargin: 4
                        spacing: 6
                        TextBox {
                            id: pass
                            placeholder: "Password"
                            secret: true
                            onAccepted: root.join(net.modelData, pass.text)
                        }
                        SmallButton { text: "Join"; accent: true; onClicked: root.join(net.modelData, pass.text) }
                    }
                }
            }
        }
    }

    Label {
        visible: root.error !== ""
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: root.error
        font.pixelSize: 11
        color: Theme.red
    }

    // ================= More =================
    Line {}
    Row_ {
        icon: "tune"
        title: "More"
        note: (root.services.some(v => v.active) ? "VPN on  ·  " : "") + "VPN & proxy, share Wi-Fi, DNS"
        trailing: root.more ? "expand_less" : "expand_more"
        onClicked: root.more = !root.more
    }
    ColumnLayout {
        visible: root.more
        Layout.fillWidth: true
        Layout.leftMargin: 4
        spacing: 8
        Label {
            visible: root.services.length > 0
            text: "VPN & proxy"
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: Theme.subtext
        }
        Repeater {
            model: root.services
            delegate: SwitchRow {
                required property var modelData
                icon: modelData.kind === "Mesh VPN" ? "hub" : modelData.kind === "Proxy" ? "alt_route" : "vpn_lock"
                title: modelData.name
                note: (root.switching === modelData.id ? "switching…" : modelData.active ? (modelData.detail || "on") : "off")
                checked: modelData.active
                onFlip: {
                    if (root.switching !== "")
                        return;
                    root.switching = modelData.id;
                    vpnSwitch.command = ["python3", root.scripts + "vpns.py", "toggle", modelData.id];
                    vpnSwitch.running = true;
                }
            }
        }

        // ================= Share Wi-Fi =================
        Row_ {
            visible: root.current !== null
            icon: "qr_code_2"
            title: "Share Wi-Fi"
            note: "QR code and password"
            trailing: root.shared !== "" ? "expand_less" : "chevron_right"
            onClicked: root.share()
        }
        RowLayout {
            visible: root.shared !== ""
            Layout.fillWidth: true
            Layout.leftMargin: 4
            spacing: 14
            Rectangle {
                implicitWidth: 150
                implicitHeight: 150
                radius: 12
                color: "white"
                Image {
                    anchors.centerIn: parent
                    width: 134
                    height: 134
                    visible: root.qr !== null
                    source: root.qr ? "file://" + root.qr.image + "?" + root.shared : ""
                    cache: false
                    smooth: false
                }
                Column {
                    anchors.centerIn: parent
                    visible: root.qr === null
                    spacing: 8
                    Icon { anchors.horizontalCenter: parent.horizontalCenter; text: root.unlocked ? "qr_code_2" : "lock"; size: 26; color: "#15151f" }
                    Label {
                        width: 130
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: root.qrNote || "Your password unlocks it"
                        font.pixelSize: 11
                        color: root.qrNote === "Wrong password" ? "#d03030" : "#15151f"
                    }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: root.shared; font.pixelSize: 13; font.weight: Font.Bold }
                Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: root.unlocked ? "Scan with a phone camera to join" : "Type your computer password"; font.pixelSize: 11; color: Theme.subtext }
                RowLayout {
                    visible: !root.unlocked
                    Layout.fillWidth: true
                    spacing: 6
                    TextBox {
                        id: sharePass
                        placeholder: "Password"
                        secret: true
                        onAccepted: { root.unlock(sharePass.text); sharePass.text = ""; }
                    }
                    SmallButton { text: "OK"; accent: true; onClicked: { root.unlock(sharePass.text); sharePass.text = ""; } }
                }
                Label {
                    visible: root.qr !== null && root.qr.security !== "nopass"
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.qr ? (root.reveal ? root.qr.password : "•".repeat(Math.min(12, root.qr.password.length))) : ""
                    font.family: "monospace"
                    font.pixelSize: 12
                }
                RowLayout {
                    visible: root.qr !== null && root.qr.security !== "nopass"
                    spacing: 6
                    SmallButton { text: root.reveal ? "Hide" : "Show"; onClicked: root.reveal = !root.reveal }
                    SmallButton { text: "Copy"; onClicked: Quickshell.execDetached(["wl-copy", root.qr.password]) }
                }
            }
        }
        Label { Layout.topMargin: 4; text: "DNS"; font.pixelSize: 11; font.weight: Font.DemiBold; color: Theme.subtext }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: root.dnsChoices
                delegate: SmallButton {
                    required property var modelData
                    Layout.fillWidth: true
                    text: modelData.label
                    accent: root.dns === modelData.id
                    onClicked: root.setDns(modelData.v4, modelData.v6)
                }
            }
        }
        Label { visible: root.dns === "custom"; text: "Custom servers are set (Fuji Settings → Wi-Fi & network)"; font.pixelSize: 10; color: Theme.subtext }
        Label { Layout.topMargin: 4; text: "Hidden network"; font.pixelSize: 11; font.weight: Font.DemiBold; color: Theme.subtext }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            TextBox { id: hidName; placeholder: "Name" }
            TextBox { id: hidPass; placeholder: "Password"; secret: true; onAccepted: hidJoin.clicked(null) }
            SmallButton {
                id: hidJoin
                text: "Join"
                accent: true
                onClicked: {
                    if (hidName.text === "")
                        return;
                    root.connecting = hidName.text;
                    root.run(["nmcli", "device", "wifi", "connect", hidName.text, "hidden", "yes"].concat(hidPass.text ? ["password", hidPass.text] : []));
                }
            }
        }
    }

    // ================= Pieces =================
    component Line: Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: Theme.border
    }

    // icon · title + note · switch (the whole row toggles)
    component SwitchRow: Rectangle {
        id: sr
        property string icon
        property string title
        property string note
        property bool checked: false
        signal flip
        Layout.fillWidth: true
        implicitHeight: 42
        radius: 10
        color: srArea.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
        MouseArea { id: srArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sr.flip() }
        RowLayout {
            anchors { fill: parent; leftMargin: 6; rightMargin: 4 }
            spacing: 12
            Icon { text: sr.icon; size: 18; color: sr.checked ? Theme.accent : Theme.subtext }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: sr.title; font.pixelSize: 12 }
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: sr.note; font.pixelSize: 10; color: Theme.subtext }
            }
            Toggle { checked: sr.checked; onToggled: sr.flip() }
        }
    }

    // icon · title + note · chevron (click)
    component Row_: Rectangle {
        id: rw
        property string icon
        property string title
        property string note
        property string trailing: "chevron_right"
        signal clicked
        Layout.fillWidth: true
        implicitHeight: 42
        radius: 10
        color: rwArea.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
        MouseArea { id: rwArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: rw.clicked() }
        RowLayout {
            anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
            spacing: 12
            Icon { text: rw.icon; size: 18; color: Theme.subtext }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: rw.title; font.pixelSize: 12 }
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: rw.note; font.pixelSize: 10; color: Theme.subtext }
            }
            Icon { text: rw.trailing; size: 18; color: Theme.subtext }
        }
    }

    component SmallButton: BarButton {
        id: sb
        property string text
        property bool accent: false
        implicitHeight: 28
        implicitWidth: sbLabel.implicitWidth + 22
        radius: 14
        color: accent ? Qt.alpha(Theme.accent, 0.2) : Qt.rgba(1, 1, 1, 0.07)
        hoverColor: accent ? Qt.alpha(Theme.accent, 0.3) : Qt.rgba(1, 1, 1, 0.13)
        Label { id: sbLabel; text: sb.text; font.pixelSize: 11; color: sb.accent ? Theme.accent : Theme.text }
    }

    component TextBox: Rectangle {
        id: tb
        property alias text: tbInput.text
        property string placeholder
        property bool secret: false
        signal accepted
        Layout.fillWidth: true
        implicitHeight: 30
        radius: 15
        color: Qt.rgba(1, 1, 1, 0.06)
        border.width: 1
        border.color: tbInput.activeFocus ? Qt.alpha(Theme.accent, 0.6) : "transparent"
        TextInput {
            id: tbInput
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            verticalAlignment: TextInput.AlignVCenter
            echoMode: tb.secret ? TextInput.Password : TextInput.Normal
            font.family: Theme.font
            font.pixelSize: 12
            color: Theme.text
            clip: true
            onAccepted: tb.accepted()
            Label { visible: tbInput.text === ""; anchors.verticalCenter: parent.verticalCenter; text: tb.placeholder; font.pixelSize: 12; color: Theme.subtext }
        }
    }
}
