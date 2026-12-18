import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire

// The bar's Sound panel: where it plays and how loud (big slider), the microphone, and each app's
// own volume. Flat sections with hairlines, like the Display panel.
ColumnLayout {
    id: root

    property bool active: false
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    // (no AirPlay / RAOP speakers: they never worked here — also switched off in
    // ~/.config/pipewire/pipewire.conf.d/90-no-airplay.conf)
    readonly property var devices: Pipewire.nodes.values.filter(n => n.audio && !n.isStream && !(n.name || "").startsWith("raop_sink"))
    readonly property var outputs: devices.filter(n => n.isSink)
    readonly property var inputs: devices.filter(n => !n.isSink)
    readonly property var apps: Pipewire.nodes.values.filter(n => n.audio && n.isStream && n.isSink)
    // Every sound on its own row (no background services), each with what it is: its own title,
    // else what the app's media player says (site + title, e.g. "YouTube · lofi beats"), else "sound 2"
    readonly property var streams: apps.filter(n => !/speech-dispatcher|^pipewire|wireplumber/i.test(appNameOf(n)))
    function appNameOf(n) {
        return (n.properties && n.properties["application.name"]) || nodeName(n);
    }
    function siteOf(url) {
        const m = (url || "").match(/^https?:\/\/(?:www\.|m\.)?([^/:]+)/);
        if (!m)
            return "";
        const known = { "youtube.com": "YouTube", "youtu.be": "YouTube", "music.youtube.com": "YouTube Music", "netflix.com": "Netflix",
            "twitch.tv": "Twitch", "open.spotify.com": "Spotify", "soundcloud.com": "SoundCloud", "primevideo.com": "Prime Video",
            "disneyplus.com": "Disney+", "vk.com": "VK", "rutube.ru": "Rutube", "kick.com": "Kick", "web.whatsapp.com": "WhatsApp",
            "discord.com": "Discord", "web.telegram.org": "Telegram" };
        return known[m[1]] || m[1];
    }
    // the app's media players (browsers publish one per playing page / tab)
    function playersOf(app) {
        const a = app.toLowerCase();
        return Mpris.players.values.filter(p => {
            const id = ((p.identity || "") + " " + (p.desktopEntry || "")).toLowerCase();
            return id.includes(a) || a.split(/\s+/).some(w => w.length > 2 && id.includes(w));
        });
    }
    function labelOf(n) {
        const app = appNameOf(n);
        const own = ((n.properties && (n.properties["media.title"] || n.properties["media.name"])) || "").replace(new RegExp("\\s*-\\s*" + app + "$", "i"), "").trim();
        const generic = own === "" || /^(audiostream|audio stream|playback|audio|output|sound|stream|webrtc.*|.*\.webm)$/i.test(own) || own.toLowerCase() === app.toLowerCase();
        if (!generic)
            return own;
        const same = streams.filter(o => appNameOf(o) === app);
        const i = same.indexOf(n);
        const players = playersOf(app).filter(p => p.trackTitle !== "");
        const p = players[i] || (players.length === 1 ? players[0] : null);
        if (p) {
            const site = siteOf(p.metadata ? p.metadata["xesam:url"] : "");
            return (site ? site + " · " : "") + p.trackTitle + (p.trackArtist && !site ? " · " + p.trackArtist : "");
        }
        return same.length > 1 ? "Sound " + (i + 1) : "";
    }
    readonly property real limit: Settings.sound && Settings.sound.volumeLimit ? Settings.sound.volumeLimit : 1 // Fuji Settings → Sound
    readonly property real step: (Settings.sound && Settings.sound.volumeStep ? Settings.sound.volumeStep : 5) / 100

    function nodeName(n) {
        return n ? n.description || n.nickname || n.name : "";
    }
    // "AD107 High Definition Audio Controller Digital Stereo (HDMI) [ASUS VG279Q1A]" → "ASUS VG279Q1A (HDMI)"
    function shortName(n) {
        const full = nodeName(n);
        const bracket = full.match(/\[([^\]]+)\]/);
        const kind = /hdmi/i.test(full) ? " (HDMI)" : /displayport/i.test(full) ? " (DisplayPort)" : "";
        if (bracket)
            return bracket[1] + kind;
        return full.replace(/\b(High Definition Audio Controller|Controller|Analog Stereo|Digital Stereo)\b/g, "").replace(/\s+/g, " ").replace(/\(\s*\)/g, "").trim() || full;
    }
    function outputIcon(n) {
        const d = nodeName(n).toLowerCase();
        return d.includes("head") || d.includes("wf-") || d.includes("buds") || d.includes("airpods") ? "headphones"
            : d.includes("hdmi") || d.includes("displayport") ? "tv" : "speaker";
    }
    function volIcon(n) {
        if (!n || n.audio.muted)
            return "volume_off";
        const v = n.audio.volume;
        return v < 0.01 ? "volume_mute" : v < 0.5 ? "volume_down" : "volume_up";
    }
    function setVolume(n, v) {
        if (!n)
            return;
        n.audio.volume = Math.max(0, Math.min(limit, v));
        if (v > 0 && n.audio.muted)
            n.audio.muted = false;
    }
    function appIcon(n) {
        const p = n.properties || {};
        const name = p["application.icon-name"] || p["application.process.binary"] || (p["application.name"] || "").toLowerCase();
        return Quickshell.iconPath(name, true) || Apps.icon(name);
    }

    Layout.fillWidth: true
    spacing: 14

    PwObjectTracker {
        objects: root.devices.concat(root.apps)
    }

    // ================= Header =================
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Rectangle {
            implicitWidth: 36
            implicitHeight: 36
            radius: 12
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.4) }
                GradientStop { position: 1; color: Qt.alpha(Theme.accent2, 0.15) }
            }
            Icon { anchors.centerIn: parent; text: root.volIcon(root.sink); size: 19; fill: true; color: Theme.text }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label { Layout.fillWidth: true; text: "Sound"; font.pixelSize: 16; font.weight: Font.Bold }
            Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.sink ? "Playing on " + root.shortName(root.sink) : "No output"
                font.pixelSize: 11
                color: Theme.subtext
            }
        }
        BarButton { // Fuji Settings → Sound
            implicitWidth: 30
            implicitHeight: 30
            radius: 15
            color: Qt.rgba(1, 1, 1, 0.06)
            hoverColor: Qt.rgba(1, 1, 1, 0.12)
            onClicked: {
                ShellState.openPanel = "";
                Quickshell.execDetached(["qs", "ipc", "call", "settings", "open", "sound"]);
            }
            Icon { text: "settings"; size: 16; color: Theme.subtext }
        }
    }

    // ================= Output =================
    Section {
        visible: root.sink !== null
        icon: root.outputIcon(root.sink)
        title: "Output"
        DeviceMenu {
            node: root.sink
            devices: root.outputs
            iconFor: n => root.outputIcon(n)
            onPicked: n => Pipewire.preferredDefaultAudioSink = n
        }
    }
    VolumeRow {
        visible: root.sink !== null
        node: root.sink
    }

    // ================= Microphone =================
    Section {
        visible: root.source !== null
        icon: root.source && root.source.audio.muted ? "mic_off" : "mic"
        title: "Microphone"
        line: true
        DeviceMenu {
            node: root.source
            devices: root.inputs
            iconFor: n => "mic"
            onPicked: n => Pipewire.preferredDefaultAudioSource = n
        }
    }
    VolumeRow {
        visible: root.source !== null
        node: root.source
        micIcons: true
    }

    // ================= Apps =================
    Section {
        visible: root.streams.length > 0
        icon: "apps"
        title: "Apps"
        line: true
        Label { text: root.streams.length + " playing"; font.pixelSize: 11; color: Theme.subtext }
    }
    Flickable {
        id: appList
        visible: root.streams.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(appCol.implicitHeight, 300)
        contentHeight: appCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: appCol.implicitHeight > appList.height ? QQC.ScrollBar.AsNeeded : QQC.ScrollBar.AlwaysOff }
        ColumnLayout {
            id: appCol
            width: appList.width - (appCol.implicitHeight > appList.height ? 10 : 0)
            spacing: 4
            Repeater {
                model: root.streams
                delegate: RowLayout {
                    id: app
                    required property var modelData
                    readonly property var lead: modelData
                    readonly property string appName: root.appNameOf(modelData)
                    readonly property string what: root.labelOf(modelData)
                    readonly property bool muted: modelData.audio.muted
                    function setAll(v) {
                        root.setVolume(modelData, v);
                    }
                    Layout.fillWidth: true
                    spacing: 10
                    Rectangle {
                        implicitWidth: 30
                        implicitHeight: 30
                        radius: 9
                        color: Qt.rgba(1, 1, 1, 0.06)
                        IconImage { anchors.centerIn: parent; implicitSize: 20; source: root.appIcon(app.lead); opacity: app.muted ? 0.4 : 1 }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        RowLayout {
                            Layout.fillWidth: true
                            Label { // what's playing (or just the app)
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: app.what !== "" ? app.what : app.appName
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: app.muted ? Theme.subtext : Theme.text
                            }
                            Label { text: app.muted ? "muted" : Math.round(app.lead.audio.volume * 100) + "%"; font.pixelSize: 11; color: Theme.subtext }
                        }
                        Label {
                            visible: app.what !== ""
                            Layout.fillWidth: true
                            Layout.topMargin: -3
                            elide: Text.ElideRight
                            text: app.appName
                            font.pixelSize: 10
                            color: Theme.subtext
                        }
                        Slider {
                            Layout.fillWidth: true
                            wheelEnabled: false // the wheel scrolls the list
                            muted: app.muted
                            value: app.lead.audio.volume / root.limit
                            onMoved: v => app.setAll(v * root.limit)
                        }
                    }
                    BarButton {
                        implicitWidth: 28
                        implicitHeight: 28
                        radius: 14
                        color: app.muted ? Qt.alpha(Theme.red, 0.18) : "transparent"
                        hoverColor: Qt.rgba(1, 1, 1, 0.1)
                        onClicked: app.modelData.audio.muted = !app.muted
                        Icon { text: app.muted ? "volume_off" : "volume_up"; size: 15; color: app.muted ? Theme.red : Theme.subtext }
                    }
                }
            }
        }
    }

    // ================= Pieces =================

    // Section heading: hairline above (optional), icon + title, something on the right
    component Section: ColumnLayout {
        id: sec
        property string icon
        property string title
        property bool line: false
        default property alias extras: secRight.data
        Layout.fillWidth: true
        spacing: 12
        Rectangle { visible: sec.line; Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Icon { text: sec.icon; size: 16; color: Theme.subtext }
            Label { Layout.fillWidth: true; text: sec.title; font.pixelSize: 12; font.weight: Font.DemiBold }
            RowLayout { id: secRight; spacing: 6 }
        }
    }

    // Round mute button + thick volume pill (drag, click, scroll in steps)
    component VolumeRow: RowLayout {
        id: vr
        property var node: null
        property bool micIcons: false
        readonly property bool muted: node !== null && node.audio.muted
        readonly property real volume: node !== null ? node.audio.volume : 0
        Layout.fillWidth: true
        spacing: 8
        BarButton {
            implicitWidth: 40
            implicitHeight: 40
            radius: 20
            color: vr.muted ? Qt.alpha(Theme.red, 0.2) : Qt.rgba(1, 1, 1, 0.07)
            hoverColor: vr.muted ? Qt.alpha(Theme.red, 0.3) : Qt.rgba(1, 1, 1, 0.13)
            onClicked: if (vr.node) vr.node.audio.muted = !vr.muted
            Icon {
                text: vr.micIcons ? (vr.muted ? "mic_off" : "mic") : root.volIcon(vr.node)
                size: 18
                fill: true
                color: vr.muted ? Theme.red : Theme.text
            }
        }
        ClippingRectangle {
            id: pill
            Layout.fillWidth: true
            implicitHeight: 40
            radius: 20
            color: Qt.rgba(1, 1, 1, 0.07)
            readonly property real fraction: Math.min(1, vr.volume / root.limit)
            function setFrom(x) {
                root.setVolume(vr.node, Math.max(0, Math.min(1, x / width)) * root.limit);
            }
            Rectangle { // filled part (grows from nothing)
                width: parent.width * pill.fraction
                height: parent.height
                opacity: vr.muted ? 0.3 : 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.55) }
                    GradientStop { position: 1; color: Qt.alpha(Theme.accent2, 0.75) }
                }
                Behavior on width { enabled: !pillArea.pressed; NumberAnimation { duration: 120 } }
            }
            Label {
                anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                text: vr.muted ? "Muted" : ""
                font.pixelSize: 12
                color: Theme.subtext
            }
            Label {
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                text: Math.round(vr.volume * 100) + "%"
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: vr.muted ? Theme.subtext : Theme.text
            }
            MouseArea {
                id: pillArea
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => pill.setFrom(mouse.x)
                onPositionChanged: mouse => { if (pressed) pill.setFrom(mouse.x); }
                onWheel: wheel => {
                    const dir = wheel.angleDelta.y > 0 ? 1 : wheel.angleDelta.y < 0 ? -1 : 0;
                    if (dir === 0)
                        return;
                    const steps = Math.round(vr.volume / root.step) + dir;
                    root.setVolume(vr.node, Math.max(0, steps * root.step));
                    wheel.accepted = true;
                }
            }
        }
    }

    // "Speakers ⌄": click for the list of devices (click again to close)
    component DeviceMenu: Rectangle {
        id: dm
        property var node: null
        property var devices: []
        property var iconFor: n => "speaker"
        signal picked(var n)
        implicitWidth: Math.min(210, dmRow.implicitWidth + 18)
        implicitHeight: 26
        radius: 13
        color: dmArea.containsMouse || pop.opened ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06)
        MouseArea { id: dmArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pop.opened ? pop.close() : pop.open() }
        RowLayout {
            id: dmRow
            anchors { fill: parent; leftMargin: 10; rightMargin: 6 }
            spacing: 3
            Label { Layout.fillWidth: true; Layout.maximumWidth: 170; elide: Text.ElideRight; text: root.shortName(dm.node); font.pixelSize: 11 }
            Icon { text: "expand_more"; size: 14; color: Theme.subtext }
        }
        QQC.Popup {
            id: pop
            y: dm.height + 4
            x: dm.width - width
            width: 260
            padding: 5
            closePolicy: QQC.Popup.CloseOnEscape | QQC.Popup.CloseOnPressOutsideParent // the button toggles it
            background: Rectangle {
                radius: 10
                color: Qt.rgba(0.12, 0.12, 0.17, 0.98)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.1)
            }
            contentItem: Column {
                spacing: 1
                Repeater {
                    model: dm.devices
                    delegate: Rectangle {
                        id: d
                        required property var modelData
                        readonly property bool current: modelData === dm.node
                        width: pop.width - 10
                        height: 32
                        radius: 6
                        color: dArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                        MouseArea {
                            id: dArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                pop.close();
                                dm.picked(d.modelData);
                            }
                        }
                        RowLayout {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                            spacing: 8
                            Icon { text: dm.iconFor(d.modelData); size: 16; color: d.current ? Theme.accent : Theme.subtext }
                            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: root.shortName(d.modelData); font.pixelSize: 12; font.weight: d.current ? Font.DemiBold : Font.Normal }
                            Icon { visible: d.current; text: "check"; size: 15; color: Theme.accent }
                        }
                    }
                }
            }
        }
    }
}
