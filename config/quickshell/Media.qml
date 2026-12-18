import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import Quickshell.Widgets

// The player in the middle of the bar: small cover · song · artist, then ⏮ ⏯ ⏭, with a thin
// progress line along the bottom. Click the song: the media panel; right click: the Relax
// sounds on / off; middle click: the window that's playing. Nothing playing: a small ♪ that opens the panel.
// Browsers often report "no next/previous track" for YouTube. Then ⏮/⏭ send YouTube's own keys
// (Alt+Left = previous video, Shift+N = next video) to the browser window; if the playing tab
// isn't the visible one it's raised first, then focus goes back to where you were.
Pill {
    id: root

    property var barWindow: null
    property real maxWidth: 420
    property bool compact: false // no song text, just cover + controls (the bar sets this when space is short)

    readonly property var player: Players.current
    readonly property bool hasPlayer: player !== null && player.trackTitle !== ""
    readonly property string titleText: player ? player.trackTitle : ""
    readonly property string artistText: player ? player.trackArtist : ""
    readonly property bool hasArt: cover.status === Image.Ready

    // Widths for the bar's space planning (fixed numbers / measured text, so no binding loops)
    readonly property real compactWidth: 118 // cover + 3 controls + padding
    readonly property real textWidth: Math.min(250, titleMetrics.width + (artistText ? artistMetrics.width + 14 : 0))
    readonly property real fullWidth: compactWidth + textWidth + 8

    TextMetrics { id: titleMetrics; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold; text: root.titleText }
    TextMetrics { id: artistMetrics; font.family: Theme.font; font.pixelSize: 12; text: root.artistText }

    // ---- YouTube in a browser: ⏮/⏭ as keys to its window ----
    readonly property var playerWindow: {
        if (!player || player.trackTitle === "")
            return null;
        return Hyprland.toplevels.values.find(t => t.title.includes(player.trackTitle)) || null;
    }
    function hyprAddress(toplevel) {
        return toplevel.address.startsWith("0x") ? toplevel.address : "0x" + toplevel.address;
    }
    function sendKey(mods, key) {
        if (playerWindow) {
            Hyprland.dispatch(`hl.dsp.send_shortcut({ mods = "${mods}", key = "${key}", window = "address:${hyprAddress(playerWindow)}" })`);
            return;
        }
        pendingKey = { mods: mods, key: key, back: Hyprland.activeToplevel ? hyprAddress(Hyprland.activeToplevel) : "" };
        player.raise();
        sendPending.restart();
    }
    property var pendingKey: null
    Timer {
        id: sendPending
        interval: 350
        onTriggered: {
            const k = root.pendingKey;
            if (k && root.playerWindow)
                Hyprland.dispatch(`hl.dsp.send_shortcut({ mods = "${k.mods}", key = "${k.key}", window = "address:${root.hyprAddress(root.playerWindow)}" })`);
            refocus.restart();
        }
    }
    Timer {
        id: refocus
        interval: 150
        onTriggered: {
            if (root.pendingKey && root.pendingKey.back !== "")
                ShellState.focusWindow(root.pendingKey.back);
            root.pendingKey = null;
        }
    }
    function previous() {
        player.canGoPrevious ? player.previous() : sendKey("ALT", "Left");
    }
    function next() {
        player.canGoNext ? player.next() : sendKey("SHIFT", "N");
    }

    spacing: 2

    // ---- Cover + song ----
    BarButton {
        id: songButton
        active: ShellState.openPanel === "media"
        // Left click: the media panel. Right click: the Relax sounds on / off (pause, play on, or the
        // last mix again). Middle click: the window that's playing (browsers ignore MPRIS "raise",
        // so its window is looked up by the song's title)
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                Ambient.quickToggle();
            else if (mouse.button === Qt.MiddleButton && root.hasPlayer) {
                if (root.playerWindow)
                    ShellState.focusWindow(root.hyprAddress(root.playerWindow));
                else if (root.player.canRaise)
                    root.player.raise();
            } else
                ShellState.togglePanel("media");
        }

        ClippingRectangle {
            readonly property var station: root.player === MusicPlayer ? MusicPlayer.stationInfo : null
            implicitWidth: 20
            implicitHeight: 20
            radius: 5
            color: station ? station.colors[0] : Qt.alpha(Theme.accent2, 0.18)
            Image {
                id: cover
                anchors.fill: parent
                visible: root.hasArt
                source: root.hasPlayer ? root.player.trackArtUrl : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 64
                asynchronous: true
            }
            // ♪, or a leaf while nature sounds play (Sounds tab)
            Icon {
                anchors.centerIn: parent
                visible: !root.hasArt
                text: parent.station ? parent.station.icon : !root.hasPlayer && Ambient.active ? "nature" : "music_note"
                size: 14
                color: parent.station ? "white" : Theme.accent2
            }
        }
        Label {
            visible: root.hasPlayer && !root.compact
            Layout.maximumWidth: Math.max(60, Math.min(250, root.maxWidth - root.compactWidth - 8))
            elide: Text.ElideRight
            textFormat: Text.StyledText
            text: "<b>" + root.esc(root.titleText) + "</b>" + (root.artistText ? "&nbsp;&nbsp;<font color='" + Theme.subtext + "'>" + root.esc(root.artistText) + "</font>" : "")
            font.pixelSize: 12
        }
    }
    function esc(s) {
        return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    // ---- ⏮ ⏯ ⏭ ----
    Repeater {
        model: root.hasPlayer ? ["skip_previous", "play", "skip_next"] : []
        delegate: BarButton {
            id: ctl
            required property string modelData
            readonly property bool isPlay: modelData === "play"
            implicitWidth: isPlay ? 28 : 24
            enabled: root.player !== null && (isPlay ? (root.player.canPlay || root.player.canPause)
                : modelData === "skip_previous" ? (root.player.canGoPrevious || root.playerWindow !== null || root.player.canRaise)
                : (root.player.canGoNext || root.playerWindow !== null || root.player.canRaise))
            onClicked: isPlay ? (root.player.isPlaying ? root.player.pause() : root.player.play())
                : modelData === "skip_previous" ? root.previous() : root.next()
            Icon {
                text: ctl.isPlay ? (root.player && root.player.isPlaying ? "pause" : "play_arrow") : ctl.modelData
                size: ctl.isPlay ? 19 : 17
                // (outline: this icon font draws filled triangles with stray lines)
                color: ctl.isPlay ? Theme.text : Theme.subtext
            }
        }
    }

    // Thin progress line along the bottom of the pill
    Rectangle {
        parent: root
        visible: root.hasPlayer && root.player.lengthSupported && root.player.length > 0
        x: root.radius / 2
        y: root.height - 3
        width: root.width - root.radius
        height: 2
        radius: 1
        color: Qt.rgba(1, 1, 1, 0.07)
        Rectangle {
            width: parent.width * (root.player && root.player.length > 0 ? Math.min(1, root.player.position / root.player.length) : 0)
            height: parent.height
            radius: 1
            color: Theme.accent2
            opacity: 0.8
        }
    }

    Dropdown {
        name: "media"
        target: songButton
        barWindow: root.barWindow
        centered: true
        panelWidth: 800
        MediaPanel { active: ShellState.openPanel === "media" }
    }
}
