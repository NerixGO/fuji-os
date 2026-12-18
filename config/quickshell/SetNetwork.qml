import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Fuji Settings → Wi-Fi & network: the bar's panel (scan, connect, DNS) plus saved networks,
// airplane mode, hotspot, hidden networks and device details
ColumnLayout {
    id: page
    spacing: 22

    property var saved: []    // [{ name, uuid, type, auto, device }]
    property var devices: []  // [{ device, type, state, connection }]
    property bool wifiOn: true
    property bool hotspotOn: false
    property string message: ""

    function refresh() {
        info.running = true;
    }
    Component.onCompleted: refresh()

    function nm(args, done) {
        const p = runner.createObject(page, { command: ["nmcli"].concat(args) });
        p.finished.connect(out => {
            if (done)
                done(out);
            refreshLater.restart();
        });
        p.running = true;
    }
    Component {
        id: runner
        Process {
            id: proc
            signal finished(string out)
            stdout: StdioCollector { id: out }
            stderr: StdioCollector { id: err }
            onExited: code => {
                page.message = code === 0 ? "" : (err.text.trim() || out.text.trim()).replace(/^Error: /, "");
                proc.finished(out.text);
                proc.destroy();
            }
        }
    }
    Timer { id: refreshLater; interval: 600; onTriggered: page.refresh() }

    // nmcli -t escapes ':' inside fields as '\:'
    function fields(line) {
        return line.replace(/\\:/g, "\u0001").split(":").map(f => f.replace(/\u0001/g, ":"));
    }

    Process {
        id: info
        command: ["sh", "-c", "nmcli -t -f NAME,UUID,TYPE,AUTOCONNECT,DEVICE connection show; echo '#'; nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device; echo '#'; nmcli radio wifi"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [c, d, r] = this.text.split("\n#\n");
                page.saved = c.trim().split("\n").filter(l => l).map(l => page.fields(l))
                    .filter(f => ["802-11-wireless", "802-3-ethernet", "vpn", "wireguard"].includes(f[2]))
                    .map(f => ({ name: f[0], uuid: f[1], type: f[2], auto: f[3] === "yes", device: f[4] }));
                page.devices = d.trim().split("\n").filter(l => l).map(l => page.fields(l))
                    .filter(f => ["wifi", "ethernet"].includes(f[1]))
                    .map(f => ({ device: f[0], type: f[1], state: f[2], connection: f[3] }));
                page.wifiOn = (r || "").trim() === "enabled";
                page.hotspotOn = page.saved.some(s => s.name === "Hotspot" && s.device);
            }
        }
    }

    SSection {
        title: "Wi-Fi"
        hint: "same as the bar's network panel"
        SSwitch {
            divider: false
            icon: "flight"
            title: "Airplane mode"
            subtitle: "Turns off Wi-Fi (and mobile broadband)"
            checked: !page.wifiOn
            onToggled: v => page.nm(["radio", "all", v ? "off" : "on"])
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            visible: page.wifiOn
            NetworkPanel { active: true }
        }
    }

    // ---- Known Wi-Fi networks: connect, auto-connect, share (QR, after your password), forget ----
    property string sharing: ""   // the network whose QR / password is shown
    property var qr: null         // { ssid, security, password, image }
    property string qrError: ""
    property bool showPass: false
    property bool asking: false   // waiting for your password
    readonly property var knownWifi: saved.filter(s => s.type === "802-11-wireless").sort((x, y) => (!!y.device - !!x.device) || x.name.localeCompare(y.name))
    readonly property var otherSaved: saved.filter(s => s.type !== "802-11-wireless")
    function share(name) {
        if (sharing === name) {
            closeShare();
            return;
        }
        sharing = name;
        qr = null;
        qrError = "";
        showPass = false;
        asking = true;
        shareAuth.running = true;
    }
    function closeShare() {
        sharing = "";
        qr = null;
        Quickshell.execDetached(["rm", "-f", (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/fuji-wifi-qr.png"]);
    }
    Component.onDestruction: closeShare()
    Process {
        id: shareAuth
        command: ["pkexec", "/usr/bin/true"]
        onExited: code => {
            page.asking = false;
            if (code === 0 && page.sharing !== "") {
                shareQr.command = ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/wifiqr.py", page.sharing];
                shareQr.running = true;
            } else {
                page.qrError = "Password needed to show it";
            }
        }
    }
    Process {
        id: shareQr
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(this.text);
                    if (r.error)
                        page.qrError = r.error;
                    else
                        page.qr = r;
                } catch (e) {
                    page.qrError = "Couldn't make the QR code";
                }
            }
        }
    }

    SSection {
        title: "Known Wi-Fi networks"
        hint: page.knownWifi.length + " saved · they connect by themselves when in range"
        Repeater {
            model: page.knownWifi
            ColumnLayout {
                id: known
                required property var modelData
                required property int index
                property bool forgetAsk: false
                Layout.fillWidth: true
                spacing: 0
                SRow {
                    divider: known.index > 0
                    icon: known.modelData.device ? "wifi" : "wifi_lock"
                    title: known.modelData.name
                    subtitle: (known.modelData.device ? "Connected" : "Saved") + (known.modelData.auto ? " · connects automatically" : " · only when you pick it")
                    Label { text: "Auto"; font.pixelSize: 11; color: Theme.subtext }
                    Toggle {
                        checked: known.modelData.auto
                        onToggled: page.nm(["connection", "modify", known.modelData.uuid, "connection.autoconnect", known.modelData.auto ? "no" : "yes"])
                    }
                    SButton {
                        text: known.modelData.device ? "Disconnect" : "Connect"
                        onClicked: page.nm(["connection", known.modelData.device ? "down" : "up", known.modelData.uuid])
                    }
                    SButton {
                        icon: "qr_code_2"
                        text: page.sharing === known.modelData.name ? "Hide" : "Share"
                        onClicked: page.share(known.modelData.name)
                    }
                    SButton { // forget: first click asks, second forgets
                        danger: true
                        icon: "delete"
                        text: known.forgetAsk ? "Forget?" : ""
                        onClicked: {
                            if (known.forgetAsk) {
                                known.forgetAsk = false;
                                page.nm(["connection", "delete", known.modelData.uuid]);
                            } else {
                                known.forgetAsk = true;
                                forgetReset.restart();
                            }
                        }
                        Timer { id: forgetReset; interval: 3000; onTriggered: known.forgetAsk = false }
                    }
                }
                // Share: QR code + password (shown after your password)
                RowLayout {
                    visible: page.sharing === known.modelData.name
                    Layout.fillWidth: true
                    Layout.leftMargin: 62
                    Layout.rightMargin: 16
                    Layout.bottomMargin: 14
                    spacing: 18
                    Rectangle {
                        implicitWidth: 168
                        implicitHeight: 168
                        radius: 14
                        color: "white"
                        Image {
                            anchors.centerIn: parent
                            width: 150
                            height: 150
                            visible: page.qr !== null
                            source: page.qr ? "file://" + page.qr.image + "?" + Date.now() : ""
                            cache: false
                            smooth: false
                        }
                        Label {
                            anchors.centerIn: parent
                            visible: page.qr === null
                            width: parent.width - 20
                            wrapMode: Text.Wrap
                            horizontalAlignment: Text.AlignHCenter
                            text: page.qrError !== "" ? page.qrError : page.asking ? "Type your password…" : "Making the code…"
                            font.pixelSize: 11
                            color: page.qrError !== "" ? Theme.red : "#15151f"
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Label { text: "Scan with a phone camera to join"; font.pixelSize: 12 }
                        RowLayout {
                            visible: page.qr !== null && page.qr.security !== "nopass"
                            spacing: 6
                            Rectangle {
                                implicitWidth: pw.implicitWidth + 22
                                implicitHeight: 30
                                radius: 8
                                color: Qt.rgba(1, 1, 1, 0.07)
                                Label {
                                    id: pw
                                    anchors.centerIn: parent
                                    text: page.qr ? (page.showPass ? page.qr.password : "•".repeat(Math.min(12, page.qr.password.length))) : ""
                                    font.family: "monospace"
                                    font.pixelSize: 12
                                }
                            }
                            SButton { icon: page.showPass ? "visibility_off" : "visibility"; onClicked: page.showPass = !page.showPass }
                            SButton { icon: "content_copy"; text: "Copy"; onClicked: Quickshell.execDetached(["wl-copy", page.qr.password]) }
                        }
                    }
                }
            }
        }
        Label {
            visible: page.knownWifi.length === 0
            Layout.margins: 16
            text: "No saved Wi-Fi networks yet"
            color: Theme.subtext
        }
    }

    SSection {
        visible: page.otherSaved.length > 0
        title: "Other connections"
        hint: "cable, VPN"
        Repeater {
            model: page.otherSaved
            SRow {
                id: other
                required property var modelData
                required property int index
                property bool forgetAsk: false
                divider: index > 0
                icon: modelData.type === "802-3-ethernet" ? "lan" : "vpn_key"
                title: modelData.name
                subtitle: (modelData.device ? "Connected · " + modelData.device : "Not connected") + (modelData.auto ? " · connects automatically" : "")
                Label { text: "Auto"; font.pixelSize: 11; color: Theme.subtext }
                Toggle {
                    checked: other.modelData.auto
                    onToggled: page.nm(["connection", "modify", other.modelData.uuid, "connection.autoconnect", other.modelData.auto ? "no" : "yes"])
                }
                SButton {
                    text: other.modelData.device ? "Disconnect" : "Connect"
                    onClicked: page.nm(["connection", other.modelData.device ? "down" : "up", other.modelData.uuid])
                }
                SButton {
                    danger: true
                    icon: "delete"
                    text: other.forgetAsk ? "Delete?" : ""
                    onClicked: {
                        if (other.forgetAsk) {
                            other.forgetAsk = false;
                            page.nm(["connection", "delete", other.modelData.uuid]);
                        } else {
                            other.forgetAsk = true;
                            otherReset.restart();
                        }
                    }
                    Timer { id: otherReset; interval: 3000; onTriggered: other.forgetAsk = false }
                }
            }
        }
    }

    SSection {
        title: "Hidden network"
        hint: "networks that don't broadcast their name"
        SRow {
            divider: false
            icon: "wifi_find"
            title: "Join"
            STextBox { id: hiddenSsid; implicitWidth: 160; placeholder: "Network name" }
            STextBox { id: hiddenPass; implicitWidth: 160; placeholder: "Password"; echoMode: TextInput.Password }
            SButton {
                text: "Connect"
                primary: true
                onClicked: if (hiddenSsid.text) page.nm(["device", "wifi", "connect", hiddenSsid.text].concat(hiddenPass.text ? ["password", hiddenPass.text] : []).concat(["hidden", "yes"]))
            }
        }
    }

    SSection {
        title: "Hotspot"
        hint: "share this computer's internet over Wi-Fi"
        SRow {
            divider: false
            icon: "wifi_tethering"
            title: page.hotspotOn ? "Hotspot is on" : "Start a hotspot"
            subtitle: page.hotspotOn ? "Wi-Fi is busy sharing; turn it off to use Wi-Fi normally" : "Uses the Wi-Fi card, so it disconnects you from your current Wi-Fi if internet comes over Wi-Fi"
            STextBox { id: hsName; visible: !page.hotspotOn; implicitWidth: 140; text: "Fuji"; placeholder: "Name" }
            STextBox { id: hsPass; visible: !page.hotspotOn; implicitWidth: 140; placeholder: "Password (8+)"; echoMode: TextInput.Password }
            SButton {
                text: page.hotspotOn ? "Stop" : "Start"
                primary: !page.hotspotOn
                onClicked: page.hotspotOn ? page.nm(["connection", "down", "Hotspot"])
                    : page.nm(["device", "wifi", "hotspot", "ssid", hsName.text || "Fuji", "password", hsPass.text])
            }
        }
    }

    SSection {
        title: "Devices"
        Repeater {
            model: page.devices
            SRow {
                required property var modelData
                required property int index
                divider: index > 0
                icon: modelData.type === "wifi" ? "wifi" : "lan"
                title: modelData.device
                subtitle: modelData.state + (modelData.connection ? " · " + modelData.connection : "")
            }
        }
        SRow {
            icon: "settings_ethernet"
            title: "Everything else"
            subtitle: "IP addresses, proxies, 802.1X, VPN setup"
            SButton { text: "Open connection editor"; onClicked: Settings.openFloating("nm-connection-editor", "820x560") }
        }
    }

    Label {
        visible: page.message !== ""
        Layout.fillWidth: true
        text: page.message
        color: Theme.red
        font.pixelSize: 12
        wrapMode: Text.WordWrap
    }
}
