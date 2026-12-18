import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Widgets

// The media panel (right click the player in the bar):
//   now playing — cover, song, which app it's in (switch when several play), seek bar, controls, volume
//   Search (YouTube) · Music (~/Music) · Playlists (yours, YouTube + local mixed) · Radio ·
//   Sounds (nature sounds to mix: Ambient.qml) · Queue; or the song's lyrics (Lyrics.qml)
// ＋ on a song adds it to a playlist. The built-in player is MusicPlayer.qml; apps (browser,
// Spotify…) come through MPRIS (Players.qml); playlists are Playlists.qml.
ColumnLayout {
    id: root

    property bool active: false
    property string tab: "discover"  // discover (search) · radio · library (your music + playlists) · sounds
    property string libView: "music" // in Library: "music" or "playlists"
    property string view: ""         // "lyrics" / "queue": opened from the player card, instead of the tabs
    readonly property var player: Players.current
    readonly property bool playing: player !== null && player.trackTitle !== ""

    // The lyrics view closes when the next song has none
    Connections {
        target: Lyrics
        function onStatusChanged() {
            if (root.view === "lyrics" && Lyrics.status !== "found" && Lyrics.status !== "loading" && Lyrics.manual === "")
                root.view = "";
        }
    }

    Layout.fillWidth: true
    spacing: 12

    onActiveChanged: {
        if (active && tab === "discover" && view === "")
            search.forceActiveFocus();
        if (!active)
            addMenu.close();
    }

    // Two columns: the player on the left, browsing on the right (wide and short, not a tower)
    RowLayout {
        Layout.fillWidth: true
        spacing: 18

        ColumnLayout {
            id: leftCol
            Layout.preferredWidth: 320
            Layout.maximumWidth: 320
            Layout.alignment: Qt.AlignTop
            spacing: 12

            // ================= Now playing: the cover, big =================
            ClippingRectangle {
                id: cover
                Layout.fillWidth: true
                implicitHeight: 210
                radius: 16
                color: "transparent"

                // No cover: the theme colours. A radio: its own artwork (its colours and icon)
                readonly property var station: root.player === MusicPlayer ? MusicPlayer.stationInfo : null
                Rectangle {
                    anchors.fill: parent
                    visible: art.status !== Image.Ready
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: cover.station ? cover.station.colors[0] : Qt.alpha(Theme.accent, 0.35) }
                        GradientStop { position: 1; color: cover.station ? cover.station.colors[1] : Qt.alpha(Theme.accent2, 0.2) }
                    }
                    Icon { // big, soft, off to the side
                        visible: cover.station !== null
                        anchors { right: parent.right; rightMargin: -20; verticalCenter: parent.verticalCenter; verticalCenterOffset: -20 }
                        text: cover.station ? cover.station.icon : ""
                        size: 190
                        // (outline: this icon font draws big filled icons with stray lines)
                        color: Qt.rgba(1, 1, 1, 0.16)
                    }
                    Label {
                        visible: cover.station !== null
                        anchors { left: parent.left; top: parent.top; leftMargin: 16; topMargin: 44 }
                        text: cover.station ? cover.station.label : ""
                        font.pixelSize: 34
                        font.weight: Font.Black
                        color: Qt.rgba(1, 1, 1, 0.9)
                    }
                    Icon {
                        visible: cover.station === null
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -24
                        text: root.playing ? "music_note" : "library_music"
                        size: 54
                        color: Qt.rgba(1, 1, 1, 0.35)
                    }
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source: root.playing ? root.player.trackArtUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 640
                }
                Rectangle { // fades into the panel, so the song name reads well
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(0.075, 0.075, 0.115, 0.05) }
                        GradientStop { position: 0.45; color: Qt.rgba(0.075, 0.075, 0.115, 0.15) }
                        GradientStop { position: 1.0; color: Qt.rgba(0.075, 0.075, 0.115, 0.96) }
                    }
                }

                // top: LIVE · via … · stop
                RowLayout {
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                    spacing: 6
                    Rectangle {
                        visible: root.player !== null && root.player.isLive === true
                        implicitWidth: liveLabel.implicitWidth + 14
                        implicitHeight: 22
                        radius: 11
                        color: Qt.alpha(Theme.red, 0.9)
                        Label { id: liveLabel; anchors.centerIn: parent; text: "LIVE"; font.pixelSize: 10; font.weight: Font.Bold; color: "white" }
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        visible: root.player !== null
                        implicitWidth: viaLabel.implicitWidth + 16
                        implicitHeight: 22
                        radius: 11
                        color: Qt.rgba(0, 0, 0, 0.45)
                        Label { id: viaLabel; anchors.centerIn: parent; text: root.player ? Players.name(root.player) : ""; font.pixelSize: 10; color: "white" }
                    }
                    Rectangle {
                        visible: MusicPlayer.running && root.player === MusicPlayer
                        implicitWidth: 22
                        implicitHeight: 22
                        radius: 11
                        color: stopArea.containsMouse ? Theme.red : Qt.rgba(0, 0, 0, 0.45)
                        Icon { anchors.centerIn: parent; text: "stop"; size: 14; color: "white" }
                        MouseArea { id: stopArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MusicPlayer.stop() }
                    }
                }

                // bottom right: Lyrics (only when this song has them), over the cover like in music apps
                Rectangle {
                    id: lyricsPill
                    visible: root.playing && !root.player.isLive && Lyrics.status === "found"
                    anchors { right: parent.right; bottom: parent.bottom; rightMargin: 10; bottomMargin: 12 }
                    implicitWidth: lpRow.implicitWidth + 18
                    implicitHeight: 26
                    radius: 13
                    color: root.view === "lyrics" ? Theme.accent : lpArea.containsMouse ? Qt.rgba(0, 0, 0, 0.62) : Qt.rgba(0, 0, 0, 0.45)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, root.view === "lyrics" ? 0 : 0.18)
                    Behavior on color { ColorAnimation { duration: 120 } }
                    MouseArea { id: lpArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.view = root.view === "lyrics" ? "" : "lyrics" }
                    Row {
                        id: lpRow
                        anchors.centerIn: parent
                        spacing: 5
                        Icon { anchors.verticalCenter: parent.verticalCenter; text: "lyrics"; size: 15; color: root.view === "lyrics" ? Theme.accentText : "white" }
                        Label { anchors.verticalCenter: parent.verticalCenter; text: "Lyrics"; font.pixelSize: 11; font.weight: Font.DemiBold; color: root.view === "lyrics" ? Theme.accentText : "white" }
                    }
                }

                // bottom: the song
                ColumnLayout {
                    anchors { left: parent.left; right: lyricsPill.visible ? lyricsPill.left : parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: lyricsPill.visible ? 8 : 14; bottomMargin: 10 }
                    spacing: 1
                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.playing ? root.player.trackTitle : "Nothing playing"
                        font.pixelSize: 19
                        font.weight: Font.Bold
                        color: "white"
                    }
                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.playing ? [root.player.trackArtist, root.player.trackAlbum].filter(s => s).join("  ·  ") || " " : "Search a song, pick a radio or put on something to relax"
                        font.pixelSize: 12
                        color: Qt.rgba(1, 1, 1, 0.7)
                    }
                }
            }

            // Several apps playing: pick which one the bar and these controls follow
            Flow {
                visible: Players.list.length > 1
                Layout.fillWidth: true
                Layout.topMargin: -4
                spacing: 6
                Repeater {
                    model: Players.list
                    delegate: Chip {
                        required property var modelData
                        icon: modelData.isPlaying ? "graphic_eq" : "pause"
                        text: Players.name(modelData)
                        selected: modelData === root.player
                        onClicked: Players.pick(modelData)
                    }
                }
            }

            // Seek bar
            ColumnLayout {
                visible: root.player !== null && root.player.lengthSupported && root.player.length > 0
                Layout.fillWidth: true
                spacing: 2
                PlayerBar {
                    step: root.player && root.player.length > 0 ? 5 / root.player.length : 0.02 // 5 s
                    value: root.player && root.player.length > 0 ? root.player.position / root.player.length : 0
                    onMoved: v => {
                        if (!root.player || !root.player.canSeek)
                            return;
                        if (root.player.seekTo) // built-in player
                            root.player.seekTo(v * root.player.length);
                        else
                            root.player.position = v * root.player.length;
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: root.player ? Players.time(root.player.position) : ""; font.pixelSize: 10; color: Theme.subtext; font.features: { "tnum": 1 } }
                    Item { Layout.fillWidth: true }
                    Label { text: root.player ? "-" + Players.time(root.player.length - root.player.position) : ""; font.pixelSize: 10; color: Theme.subtext; font.features: { "tnum": 1 } }
                }
            }

            // Controls
            RowLayout {
                visible: root.player !== null
                Layout.alignment: Qt.AlignHCenter
                spacing: 6
                Ctl {
                    icon: "shuffle"
                    small: true
                    enabled: root.player && root.player.shuffleSupported
                    on: root.player && root.player.shuffle
                    onClicked: root.player.setShuffle ? root.player.setShuffle(!root.player.shuffle) : root.player.shuffle = !root.player.shuffle
                }
                Ctl { icon: "replay_10"; small: true; enabled: root.player && root.player.canSeek; onClicked: root.player.seek(-10) }
                Ctl { icon: "skip_previous"; enabled: root.player && root.player.canGoPrevious; onClicked: root.player.previous() }
                Ctl {
                    icon: root.player && root.player.isPlaying ? "pause" : "play_arrow"
                    big: true
                    enabled: root.player && (root.player.canPlay || root.player.canPause)
                    onClicked: root.player.isPlaying ? root.player.pause() : root.player.play()
                }
                Ctl { icon: "skip_next"; enabled: root.player && root.player.canGoNext; onClicked: root.player.next() }
                Ctl { icon: "forward_10"; small: true; enabled: root.player && root.player.canSeek; onClicked: root.player.seek(10) }
                Ctl {
                    icon: root.player && root.player.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                    small: true
                    enabled: root.player && root.player.loopSupported
                    on: root.player && root.player.loopState !== MprisLoopState.None
                    onClicked: {
                        // off → whole list → this song → off
                        const next = root.player.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                            : root.player.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None;
                        if (root.player.setLoop)
                            root.player.setLoop(next);
                        else
                            root.player.loopState = next;
                    }
                }
            }

            // Volume (of this player)
            RowLayout {
                visible: root.player !== null && root.player.volumeSupported
                Layout.fillWidth: true
                spacing: 10
                Item { // as wide as the % on the other side: the bar is centred, so 50% is the middle of the panel
                    Layout.preferredWidth: 34
                    implicitHeight: 16
                    Icon { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "volume_down"; size: 19; color: Theme.subtext }
                }
                PlayerBar {
                    value: root.player ? root.player.volume : 0
                    onMoved: v => root.player.setVolume ? root.player.setVolume(v) : root.player.volume = v
                }
                Label {
                    Layout.preferredWidth: 34
                    horizontalAlignment: Text.AlignRight
                    text: root.player ? Math.round(root.player.volume * 100) + "%" : ""
                    font.pixelSize: 11
                    font.features: { "tnum": 1 }
                    color: Theme.subtext
                }
            }

            // Queue · Lyrics · Save: what you can do with what's playing
            RowLayout {
                visible: root.playing
                Layout.fillWidth: true
                spacing: 6
                Action {
                    visible: root.player === MusicPlayer && MusicPlayer.running
                    icon: "queue_music"
                    text: "Queue"
                    count: root.upNext
                    on: root.view === "queue"
                    onClicked: root.view = root.view === "queue" ? "" : "queue"
                }
                Action { // this song → a playlist (built-in player: it knows the file / link)
                    id: saveNow
                    visible: root.player === MusicPlayer && MusicPlayer.currentPath !== "" && !MusicPlayer.isLive
                    readonly property var savedIn: root.player === MusicPlayer && MusicPlayer.currentPath !== "" ? Playlists.containing({ src: MusicPlayer.currentPath }) : []
                    icon: savedIn.length > 0 ? "playlist_add_check" : "playlist_add"
                    text: savedIn.length === 0 ? "Save" : savedIn.length === 1 ? "In " + savedIn[0].name : "In " + savedIn.length + " playlists"
                    on: savedIn.length > 0
                    onClicked: root.openAddMenu({ src: MusicPlayer.currentPath, kind: MusicPlayer.currentPath.startsWith("/") ? "local" : "yt",
                        title: MusicPlayer.trackTitle, artist: MusicPlayer.trackArtist || "", thumb: MusicPlayer.trackArtUrl || "", duration: MusicPlayer.length || 0 }, saveNow)
                }
            }

        }

        Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: Theme.border }

        ColumnLayout {
            id: rightCol
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: 12

            // ================= Search · Radio · Library · Relax: one bar across the whole width,
            // four equal parts, a soft highlight that slides to the chosen one =================
            Rectangle {
                id: tabs
                readonly property var items: [
                    { id: "discover", icon: "search", label: "Search" },
                    { id: "radio", icon: "radio", label: "Radio" },
                    { id: "library", icon: "library_music", label: "Library" },
                    { id: "sounds", icon: "spa", label: "Relax" }
                ]
                readonly property int chosen: root.view === "" ? items.findIndex(t => t.id === root.tab) : -1
                readonly property real part: (width - 8) / items.length
                Layout.fillWidth: true
                Layout.rightMargin: 14 // in line with the content's scrollbar lane
                implicitHeight: 40
                radius: 20
                color: Qt.rgba(1, 1, 1, 0.045)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.06)

                Rectangle { // the highlight
                    visible: tabs.chosen >= 0
                    x: 4 + Math.max(0, tabs.chosen) * tabs.part
                    y: 4
                    width: tabs.part
                    height: parent.height - 8
                    radius: height / 2
                    color: Qt.alpha(Theme.accent, 0.2)
                    border.width: 1
                    border.color: Qt.alpha(Theme.accent, 0.4)
                    Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                }
                Row {
                    anchors { fill: parent; margins: 4 }
                    Repeater {
                        model: tabs.items
                        delegate: MouseArea {
                            id: tabBtn
                            required property var modelData
                            required property int index
                            readonly property bool chosen: tabs.chosen === index
                            width: tabs.part
                            height: parent.height
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.view = "";
                                root.tab = modelData.id;
                                if (modelData.id === "library")
                                    MusicPlayer.scanLibrary();
                                else if (modelData.id === "radio")
                                    MusicPlayer.warmStations();
                                else if (modelData.id === "discover")
                                    search.forceActiveFocus();
                            }
                            Rectangle { // hover
                                anchors.fill: parent
                                radius: height / 2
                                color: Qt.rgba(1, 1, 1, tabBtn.containsMouse && !tabBtn.chosen ? 0.05 : 0)
                            }
                            Row {
                                anchors.centerIn: parent
                                spacing: 7
                                Icon { anchors.verticalCenter: parent.verticalCenter; text: tabBtn.modelData.icon; size: 18; fill: tabBtn.chosen; color: tabBtn.chosen ? Theme.accent : tabBtn.containsMouse ? Theme.text : Theme.subtext }
                                Label {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tabBtn.modelData.label
                                    font.pixelSize: 13
                                    font.weight: tabBtn.chosen ? Font.DemiBold : Font.Medium
                                    color: tabBtn.chosen ? Theme.text : tabBtn.containsMouse ? Theme.text : Theme.subtext
                                }
                            }
                        }
                    }
                }
            }

            // ================= What the tab (or Queue / Lyrics) shows: as tall as it needs (up to 340,
            // then it scrolls); a change of size glides instead of jumping =================
            Item {
                Layout.fillWidth: true
                // as tall as the player column next to it (the panel is one even block)
        readonly property real areaHeight: Math.max(300, leftCol.implicitHeight - tabs.implicitHeight - 12)
        readonly property bool ownScroll: (root.view === "" && root.tab === "library" && root.libView === "music") || (root.view === "queue" && root.queueUsable && root.upNext > 0)
                id: area
        implicitHeight: areaHeight
                Behavior on implicitHeight { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Flickable {
                    id: contentFlick
                    anchors.fill: parent
                    interactive: !parent.ownScroll // the music page scrolls in its own list: one scroll, not two
                    contentHeight: contentCol.implicitHeight + 4
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    QQC.ScrollBar.vertical: ThinScroll {}
                    ColumnLayout {
                        id: contentCol
                        width: contentFlick.width - 14 // a lane on the right for the scrollbar, always (nothing jumps)
                        spacing: 12

                        Label {
                            visible: MusicPlayer.nowLoading !== ""
                            Layout.fillWidth: true
                            Layout.topMargin: -4
                            elide: Text.ElideRight
                            text: MusicPlayer.nowLoading
                            font.pixelSize: 11
                            color: Theme.accent
                        }

                        // ================= Lyrics (instead of the tabs) =================
                        ColumnLayout {
                            visible: root.view === "lyrics"
                            Layout.fillWidth: true
                            spacing: 10

                            Header {
                                back: true
                                onBackClicked: root.view = ""
                                title: "Lyrics"
                                subtitle: Lyrics.status === "loading" ? "Looking for the lyrics…"
                                    : Lyrics.status === "found" ? (Lyrics.synced ? "Follows the song  ·  click a line to jump there" : "Not timed for this song")
                                    : Lyrics.status === "instrumental" ? "Instrumental" : "Not found"
                                // the subtitles at the bottom of the screen, on / off
                                Chip {
                                    visible: Lyrics.synced
                                    icon: "subtitles"
                                    text: "Subtitles"
                                    selected: Lyrics.onScreen
                                    onClicked: Lyrics.onScreen = !Lyrics.onScreen
                                }
                            }

                            // Timed lyrics: karaoke-style, the current line big in the middle, the rest fading out
                            Item {
                                visible: Lyrics.synced
                                Layout.fillWidth: true
                                implicitHeight: area.areaHeight - 54 // the area under the header: nothing to scroll
                                ListView {
                                    id: lyricLines
                                    anchors.fill: parent
                                    clip: true
                                    spacing: 10
                                    model: Lyrics.lines
                                    // follows the song, until you scroll it yourself (then "Current line" brings it back)
                                    property bool follow: true
                                    onMovementStarted: follow = false
                                    function backToLine() {
                                        follow = true;
                                        positionViewAtIndex(Math.max(0, Lyrics.index), ListView.Center);
                                    }
                                    // before the first line: stay at the top line (not "nowhere", which jumped)
                                    currentIndex: Math.max(0, Lyrics.index)
                                    // the current line glides to the middle on every change (not in jumps)
                                    highlightRangeMode: follow ? ListView.StrictlyEnforceRange : ListView.NoHighlightRange
                                    preferredHighlightBegin: height / 2 - 18
                                    preferredHighlightEnd: height / 2 + 18
                                    highlightMoveDuration: 450
                                    highlightMoveVelocity: -1
                                    boundsBehavior: Flickable.StopAtBounds
                                    header: Item { height: lyricLines.height / 2 - 20 }
                                    footer: Item { height: lyricLines.height / 2 - 20 }
                                    delegate: Label {
                                        id: ln
                                        required property var modelData
                                        required property int index
                                        readonly property bool now: index === Lyrics.index
                                        width: lyricLines.width
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.Wrap
                                        text: modelData.text || "♪"
                                        // every line the same size (so nothing below shifts); the current one is drawn bigger
                                        font.pixelSize: 17
                                        // (one weight for all lines: a bolder current line would wrap differently and shift the rest)
                                        font.weight: Font.DemiBold
                                        readonly property int away: Math.abs(index - Lyrics.index) // lines from the current one
                                        scale: now ? 1.0 : 0.8
                                        transformOrigin: Item.Center
                                        color: "white"
                                        // dimmer the further from the current line; sung lines a bit dimmer still
                                        opacity: now || lnArea.containsMouse ? 1 : Math.max(0.16, (away === 1 ? 0.55 : away === 2 ? 0.38 : 0.26) - (index < Lyrics.index ? 0.08 : 0))
                                        Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
                                        Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
                                        MouseArea {
                                            id: lnArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.seekTo(ln.modelData.t);
                                                lyricLines.follow = true;
                                            }
                                        }
                                    }
                                }
                                Rectangle { // fade at the top and bottom
                                    anchors { left: parent.left; right: parent.right; top: parent.top }
                                    height: 50
                                    gradient: Gradient {
                                        GradientStop { position: 0; color: Qt.rgba(0.075, 0.075, 0.115, 1) }
                                        GradientStop { position: 1; color: Qt.rgba(0.075, 0.075, 0.115, 0) }
                                    }
                                }
                                Rectangle {
                                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                    height: 50
                                    gradient: Gradient {
                                        GradientStop { position: 0; color: Qt.rgba(0.075, 0.075, 0.115, 0) }
                                        GradientStop { position: 1; color: Qt.rgba(0.075, 0.075, 0.115, 1) }
                                    }
                                }
                                BackPill {
                                    visible: !lyricLines.follow
                                    icon: "vertical_align_center"
                                    text: "Current line"
                                    onClicked: lyricLines.backToLine()
                                }
                            }

                            Flickable { // not timed: just the text
                                visible: !Lyrics.synced && Lyrics.plain !== ""
                                Layout.fillWidth: true
                                implicitHeight: area.areaHeight - 54
                                contentHeight: plainText.implicitHeight
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                QQC.ScrollBar.vertical: ThinScroll {}
                                Label {
                                    id: plainText
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.Wrap
                                    lineHeight: 1.35
                                    text: Lyrics.plain
                                    font.pixelSize: 13
                                    color: Qt.rgba(1, 1, 1, 0.7)
                                }
                            }

                        }

                        // ================= Search (YouTube) =================
                        ColumnLayout {
                            visible: root.view === "" && root.tab === "discover"
                            Layout.fillWidth: true
                            spacing: 6

                            SearchBox {
                                busy: MusicPlayer.searching
                                placeholder: "Songs, artists, albums…  (Enter)"
                                input: search
                                TextInput {
                                    id: search
                                    Layout.fillWidth: true
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    color: Theme.text
                                    clip: true
                                    onAccepted: MusicPlayer.find(text)
                                    Keys.onEscapePressed: text = ""
                                }
                            }

                            ListView {
                                id: results
                                Layout.fillWidth: true
                                implicitHeight: contentHeight
                        interactive: false // (the whole area scrolls)
                                clip: true
                                spacing: 2
                                boundsBehavior: Flickable.StopAtBounds
                                model: MusicPlayer.results

                                delegate: SongRow {
                                    id: res
                                    required property var modelData
                                    width: results.width - (results.contentHeight > results.height ? 8 : 0)
                                    thumb: modelData.thumb
                                    thumbWide: true
                                    badge: modelData.duration > 0 ? Players.time(modelData.duration) : ""
                                    title: modelData.title
                                    subtitle: modelData.channel
                                    onClicked: MusicPlayer.playResult(res.modelData)

                                    IconButton { visible: res.hovered; icon: "queue_music"; onClicked: { MusicPlayer.enqueue(res.modelData); root.say("Added to queue"); } }
                                    IconButton { id: resAdd; visible: res.hovered; icon: "playlist_add"; onClicked: root.openAddMenu(res.modelData, resAdd) }
                                    // Save to Music (MP3 with cover): % while it downloads (click = cancel), ✓ when saved
                                    BarButton {
                                        id: dl
                                        readonly property var st: MusicPlayer.saving[res.modelData.id] || null
                                        readonly property bool busy: st !== null && (st.state === "downloading" || st.state === "converting")
                                        visible: res.hovered || st !== null
                                        implicitWidth: busy ? 46 : 28
                                        implicitHeight: 28
                                        radius: 14
                                        onClicked: MusicPlayer.save(res.modelData)
                                        HoverHandler { id: dlHover }
                                        Tip {
                                            target: dl
                                            show: dlHover.hovered
                                            text: !dl.st ? "Download to your music" : dl.busy ? "Downloading… click to cancel"
                                                : dl.st.state === "done" ? "Saved in your music" : "Download failed: click to retry"
                                        }
                                        Icon {
                                            visible: !dl.busy
                                            text: !dl.st ? "download" : dl.st.state === "done" ? "check_circle" : "error"
                                            fill: dl.st !== null
                                            size: 16
                                            color: !dl.st ? Theme.subtext : dl.st.state === "done" ? Theme.accent2 : Theme.red
                                        }
                                        Label {
                                            visible: dl.busy
                                            text: dl.st && dl.st.state === "converting" ? "mp3…" : Math.round((dl.st ? dl.st.percent : 0) * 100) + "%"
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                            font.features: { "tnum": 1 }
                                            color: Theme.accent2
                                        }
                                    }
                                }
                            }

                            Hint { // empty search
                                visible: MusicPlayer.results.length === 0 && !MusicPlayer.searching
                                text: "Search YouTube: it plays right here in the background.\nHover a song to queue it, ＋ add it to a playlist or ⬇ save it."
                            }
                        }

                        // ================= Music (~/Music): search, folders → songs =================
                        // ---- Library: Your music | Playlists, and the search, in one row ----
                        RowLayout {
                            id: libTop
                            visible: root.view === "" && root.tab === "library"
                            Layout.fillWidth: true
                            Layout.rightMargin: 12
                            spacing: 10
                            Switch2 { // Library: your music | playlists
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: 210
                                implicitHeight: 36
                                options: [{ id: "music", label: "Your music" }, { id: "playlists", label: "Playlists" }]
                                current: root.libView
                                onPicked: which => root.libView = which
                            }
                            SearchBox {
                                id: libBox
                                visible: root.libView === "music" && MusicPlayer.library.length > 0
                                placeholder: "Search your music…"
                                input: libSearch
                                TextInput {
                                    id: libSearch
                                    Layout.fillWidth: true
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    color: Theme.text
                                    clip: true
                                    onTextChanged: libDelay.restart()
                                    onAccepted: { root.libQuery = text; if (root.libResults.length) MusicPlayer.playSongs("Search: " + text.trim(), root.libResults, 0); }
                                    Keys.onEscapePressed: text = ""
                                    Timer { id: libDelay; interval: 180; onTriggered: root.libQuery = libSearch.text } // not on every key
                                }
                            }
                            Item { visible: !libBox.visible; Layout.fillWidth: true }
                        }


                        // ---- Your music: the search stays on top; under it the folders (a card with Play all /
                        // Shuffle, then colourful tiles), or a folder's songs / the search results ----

                        GridView {
                            id: folderGrid
                            visible: root.view === "" && root.tab === "library" && root.libView === "music" && !root.libSongsMode
                            Layout.fillWidth: true
                            implicitHeight: area.areaHeight - 36 - 12 - 4
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            cellWidth: Math.floor((width - 12) / 2)
                            cellHeight: 64
                            model: visible ? MusicPlayer.folders : []
                            // from the very top (the card first), also when the folders arrive after the grid was made
                            onCountChanged: Qt.callLater(() => { contentY = originY; })
                            QQC.ScrollBar.vertical: ThinScroll {}

                            header: Item {
                                width: folderGrid.width - 12
                                height: MusicPlayer.library.length > 0 ? 50 : 0
                                // all of it, in one slim line: the numbers, Play all, Shuffle
                                Rectangle {
                                    visible: MusicPlayer.library.length > 0
                                    anchors { left: parent.left; right: parent.right; top: parent.top }
                                    height: 44
                                    radius: 15
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.22) }
                                        GradientStop { position: 1; color: Qt.alpha(Theme.accent2, 0.1) }
                                    }
                                    border.width: 1
                                    border.color: Qt.alpha(Theme.accent, 0.25)
                                    RowLayout {
                                        anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
                                        spacing: 10
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1
                                            Label { text: MusicPlayer.library.length + " songs  ·  " + MusicPlayer.folders.length + " folders"; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text }
                                        }
                                        // ▶ Play all ┃ ⇄ : one pill, two halves
                                        Rectangle {
                                            implicitWidth: splitRow.implicitWidth
                                            implicitHeight: 30
                                            radius: 15
                                            color: Qt.alpha(Theme.accent, 0.14) // soft, not a bright fill
                                            border.width: 1
                                            border.color: Qt.alpha(Theme.accent, 0.3)
                                            clip: true
                                            Row {
                                                id: splitRow
                                                height: parent.height
                                                Rectangle { // play all
                                                    width: paRow.implicitWidth + 24
                                                    height: parent.height
                                                    color: "transparent" // (no square highlight inside the round pill: hover brightens the text)
                                                    MouseArea { id: paArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MusicPlayer.playFolder("", 0) }
                                                    Row {
                                                        id: paRow
                                                        anchors.centerIn: parent
                                                        spacing: 4
                                                        Icon { anchors.verticalCenter: parent.verticalCenter; text: "play_arrow"; size: 17; color: paArea.containsMouse ? Theme.text : Theme.accent }
                                                        Label { anchors.verticalCenter: parent.verticalCenter; text: "Play all"; font.pixelSize: 12; font.weight: Font.DemiBold; color: paArea.containsMouse ? Theme.text : Theme.accent }
                                                    }
                                                }
                                                Rectangle { width: 1; height: parent.height - 12; anchors.verticalCenter: parent.verticalCenter; color: Qt.alpha(Theme.accent, 0.3) }
                                                Rectangle { // shuffle
                                                    width: 36
                                                    height: parent.height
                                                    color: "transparent"
                                                    MouseArea { id: shArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MusicPlayer.shuffleFolder("") }
                                                    Icon { anchors.centerIn: parent; anchors.horizontalCenterOffset: -2; text: "shuffle"; size: 17; color: shArea.containsMouse ? Theme.text : Theme.accent }
                                                    Tip { target: parent; show: shArea.containsMouse; text: "Shuffle all" }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            delegate: Item {
                                id: fCell
                                required property var modelData
                                required property int index
                                readonly property bool here: MusicPlayer.currentFolder === modelData.name
                                // each folder its own colour (from its name), so they're told apart at a glance
                                readonly property color hue: root.folderHue(modelData.name)
                                width: folderGrid.cellWidth
                                height: folderGrid.cellHeight
                                Rectangle {
                                    anchors { fill: parent; rightMargin: 8; bottomMargin: 8 }
                                    radius: 12
                                    color: fCell.here ? Qt.alpha(Theme.accent, 0.14) : fArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.04)
                                    border.width: 1
                                    border.color: fCell.here ? Qt.alpha(Theme.accent, 0.45) : "transparent"
                                    MouseArea { id: fArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.folder = fCell.modelData.name }
                                    RowLayout {
                                        anchors { fill: parent; leftMargin: 8; rightMargin: 10 }
                                        spacing: 10
                                        Rectangle {
                                            implicitWidth: 38
                                            implicitHeight: 38
                                            radius: 10
                                            color: Qt.alpha(fCell.hue, 0.22)
                                            Icon { anchors.centerIn: parent; text: fCell.here ? "graphic_eq" : "folder"; size: 20; fill: true; color: fCell.here ? Theme.accent : fCell.hue }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 0
                                            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: fCell.modelData.name; font.pixelSize: 12; font.weight: Font.DemiBold; color: fCell.here ? Theme.accent : Theme.text }
                                            Label { text: (fCell.modelData.count === 1 ? "1 song" : fCell.modelData.count + " songs") + (fCell.here ? "  ·  playing" : ""); font.pixelSize: 10; color: Theme.subtext }
                                        }
                                    }
                                }
                            }
                            footer: Hint {
                                width: folderGrid.width - 12
                                visible: MusicPlayer.library.length === 0
                                text: MusicPlayer.library.length === 0 ? "Your music is ~/Music. Search a song and press ⬇ to save it here, or put your own files in that folder." : ""
                            }
                            onVisibleChanged: if (visible) Qt.callLater(() => { contentY = originY; }) // from the very top: the card first
                        }

                        ListView {
                            id: musicList
                            visible: root.view === "" && root.tab === "library" && root.libView === "music" && root.libSongsMode
                            Layout.fillWidth: true
                            implicitHeight: area.areaHeight - 36 - 12 - 4
                            clip: true
                            spacing: 2
                            boundsBehavior: Flickable.StopAtBounds
                            reuseItems: true
                            cacheBuffer: 240
                            model: visible ? root.folderSongs : []
                            QQC.ScrollBar.vertical: ThinScroll {}
                            header: ColumnLayout {
                                width: musicList.width - 12
                                spacing: 0
                                Header { // a folder, or the search
                                    back: !root.libSearching
                                    onBackClicked: root.folder = ""
                                    title: root.libSearching ? "Found in your music" : root.folder
                                    subtitle: root.folderSongs.length === 1 ? "1 song" : root.folderSongs.length + " songs"
                                    Chip {
                                        visible: root.folderSongs.length > 0
                                        icon: "play_arrow"
                                        text: "Play"
                                        selected: true
                                        onClicked: root.playSong(0)
                                    }
                                    Chip {
                                        visible: root.folderSongs.length > 1
                                        icon: "shuffle"
                                        text: "Shuffle"
                                        onClicked: root.libSearching ? MusicPlayer.playSongs("Search: " + root.libQuery.trim() + " · shuffle", root.libResults, 0, true)
                                            : MusicPlayer.shuffleFolder(root.folder)
                                    }
                                    IconButton {
                                        icon: "folder_open"
                                        onClicked: {
                                            ShellState.openPanel = "";
                                            Quickshell.execDetached(["dolphin", MusicPlayer.musicDir + (root.folder !== "" ? "/" + root.folder : "")]);
                                        }
                                    }
                                }
                                Item { implicitHeight: 8 }
                            }
                            footer: Hint {
                                width: musicList.width - 12
                                visible: text !== ""
                                text: root.libSearching && root.libResults.length === 0 ? "No song in your music matches “" + root.libQuery.trim() + "”" : ""
                            }
                            delegate: SongRow {
                                id: song
                                required property var modelData
                                required property int index
                                readonly property bool playingNow: MusicPlayer.running && MusicPlayer.currentPath === modelData.path
                                width: musicList.width - 12
                                highlighted: playingNow
                                tile: true
                                tileColor: playingNow ? "" : Qt.alpha(root.folderHue(modelData.folder), 0.2)
                                icon: playingNow ? "graphic_eq" : "music_note"
                                iconColor: playingNow ? Theme.accent : root.folderHue(modelData.folder)
                                title: modelData.title
                                titleColor: playingNow ? Theme.accent : Theme.text
                                subtitle: [modelData.artist, root.libSearching ? modelData.folder : ""].filter(t => t).join("  ·  ")
                                onClicked: root.playSong(index)
                                IconButton { visible: song.hovered; icon: "queue_music"; onClicked: { MusicPlayer.enqueue(song.modelData); root.say("Added to queue"); } }
                                IconButton { id: songAdd; visible: song.hovered; icon: "playlist_add"; onClicked: root.openAddMenu(song.modelData, songAdd) }
                            }
                            onVisibleChanged: if (visible) Qt.callLater(() => { contentY = originY; })
                        }


                        // ================= Playlists =================
                        // ---- All playlists: cards ----
                        GridLayout {
                            visible: root.view === "" && root.tab === "library" && root.libView === "playlists" && root.shownList === null
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 10
                            rowSpacing: 10

                            Rectangle { // + New playlist (click: type its name)
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                Layout.maximumWidth: (contentCol.width - 10) / 2
                                implicitHeight: 128
                                radius: 14
                                color: newArea.containsMouse && !root.naming ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.035)
                                border.width: 1
                                border.color: root.naming ? Qt.alpha(Theme.accent, 0.5) : Qt.rgba(1, 1, 1, 0.1)
                                MouseArea {
                                    id: newArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.naming = true;
                                        newList.forceActiveFocus();
                                    }
                                }
                                ColumnLayout {
                                    anchors.centerIn: parent
                                    width: parent.width - 24
                                    spacing: 8
                                    Rectangle {
                                        Layout.alignment: Qt.AlignHCenter
                                        implicitWidth: 40
                                        implicitHeight: 40
                                        radius: 20
                                        color: Qt.alpha(Theme.accent, 0.16)
                                        Icon { anchors.centerIn: parent; text: "add"; size: 22; color: Theme.accent }
                                    }
                                    Label {
                                        visible: !root.naming
                                        Layout.alignment: Qt.AlignHCenter
                                        text: "New playlist"
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                    TextInput {
                                        id: newList
                                        visible: root.naming
                                        Layout.fillWidth: true
                                        horizontalAlignment: TextInput.AlignHCenter
                                        font.family: Theme.font
                                        font.pixelSize: 12
                                        color: Theme.text
                                        clip: true
                                        onAccepted: {
                                            if (text.trim() !== "") {
                                                root.openList = Playlists.create(text);
                                                text = "";
                                            }
                                            root.naming = false;
                                        }
                                        Keys.onEscapePressed: { text = ""; root.naming = false; }
                                        onActiveFocusChanged: if (!activeFocus && text === "") root.naming = false
                                        Label { visible: newList.text === ""; anchors.centerIn: parent; text: "Name, then Enter"; font.pixelSize: 12; color: Theme.subtext }
                                    }
                                }
                            }

                            Repeater {
                                model: Playlists.lists
                                delegate: Rectangle {
                                    id: card
                                    required property var modelData
                                    readonly property string cover: Playlists.cover(modelData)
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    Layout.maximumWidth: (contentCol.width - 10) / 2
                                    implicitHeight: 128
                                    radius: 14
                                    color: cardArea.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.035)
                                    MouseArea {
                                        id: cardArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.openList = card.modelData.id
                                    }
                                    ClippingRectangle {
                                        id: cardArt
                                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                                        height: 76
                                        radius: 10
                                        color: "transparent"
                                        Rectangle { // (a ClippingRectangle can't take a gradient)
                                            anchors.fill: parent
                                            gradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.35) }
                                                GradientStop { position: 1; color: Qt.alpha(Theme.accent2, 0.25) }
                                            }
                                        }
                                        Image {
                                            anchors.fill: parent
                                            visible: card.cover !== ""
                                            source: card.cover
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            sourceSize.width: 240
                                        }
                                        Icon { anchors.centerIn: parent; visible: card.cover === ""; text: "queue_music"; size: 30; color: Qt.rgba(1, 1, 1, 0.7) }
                                        Rectangle { // play it straight away
                                            visible: cardArea.containsMouse && card.modelData.items.length > 0
                                            anchors { right: parent.right; bottom: parent.bottom; margins: 6 }
                                            width: 32
                                            height: 32
                                            radius: 16
                                            color: Theme.accent
                                            Icon { anchors.centerIn: parent; text: "play_arrow"; size: 20; color: Theme.accentText }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Playlists.play(card.modelData.id, 0, false) }
                                        }
                                    }
                                    ColumnLayout {
                                        anchors { left: parent.left; right: parent.right; top: cardArt.bottom; leftMargin: 10; rightMargin: 10; topMargin: 6 }
                                        spacing: 0
                                        Label { Layout.fillWidth: true; elide: Text.ElideRight; text: card.modelData.name; font.pixelSize: 12; font.weight: Font.DemiBold }
                                        Label {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: (card.modelData.items.length === 1 ? "1 song" : card.modelData.items.length + " songs") + (Playlists.length(card.modelData) ? "  ·  " + Playlists.length(card.modelData) : "")
                                            font.pixelSize: 10
                                            color: Theme.subtext
                                        }
                                    }
                                }
                            }
                        }

                        // ---- One playlist ----
                        ColumnLayout {
                            visible: root.view === "" && root.tab === "library" && root.libView === "playlists" && root.shownList !== null
                            Layout.fillWidth: true
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12
                                IconButton { Layout.alignment: Qt.AlignTop; icon: "arrow_back"; onClicked: root.openList = "" }
                                ClippingRectangle {
                                    implicitWidth: 64
                                    implicitHeight: 64
                                    radius: 12
                                    color: "transparent"
                                    Rectangle { // (a ClippingRectangle can't take a gradient)
                                        anchors.fill: parent
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.35) }
                                            GradientStop { position: 1; color: Qt.alpha(Theme.accent2, 0.25) }
                                        }
                                    }
                                    Image {
                                        anchors.fill: parent
                                        source: root.shownList ? Playlists.cover(root.shownList) : ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        sourceSize.width: 160
                                    }
                                    Icon { anchors.centerIn: parent; visible: !root.shownList || Playlists.cover(root.shownList) === ""; text: "queue_music"; size: 26; color: Qt.rgba(1, 1, 1, 0.7) }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Label {
                                        visible: !root.renaming
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: root.shownList ? root.shownList.name : ""
                                        font.pixelSize: 16
                                        font.weight: Font.Bold
                                        MouseArea { // click the name to rename
                                            anchors.fill: parent
                                            cursorShape: Qt.IBeamCursor
                                            onClicked: {
                                                root.renaming = true;
                                                renameField.text = root.shownList.name;
                                                renameField.forceActiveFocus();
                                                renameField.selectAll();
                                            }
                                        }
                                    }
                                    TextInput {
                                        id: renameField
                                        visible: root.renaming
                                        Layout.fillWidth: true
                                        font.family: Theme.font
                                        font.pixelSize: 16
                                        font.weight: Font.Bold
                                        color: Theme.text
                                        selectionColor: Qt.alpha(Theme.accent, 0.4)
                                        clip: true
                                        onAccepted: {
                                            Playlists.rename(root.openList, text);
                                            root.renaming = false;
                                        }
                                        Keys.onEscapePressed: root.renaming = false
                                        onActiveFocusChanged: if (!activeFocus) root.renaming = false
                                    }
                                    Label {
                                        text: root.shownList ? (root.shownList.items.length === 1 ? "1 song" : root.shownList.items.length + " songs") + (Playlists.length(root.shownList) ? "  ·  " + Playlists.length(root.shownList) : "") : ""
                                        font.pixelSize: 11
                                        color: Theme.subtext
                                    }
                                    RowLayout {
                                        Layout.topMargin: 4
                                        spacing: 6
                                        Chip {
                                            visible: root.shownList !== null && root.shownList.items.length > 0
                                            icon: "play_arrow"
                                            text: "Play"
                                            selected: true
                                            onClicked: Playlists.play(root.openList, 0, false)
                                        }
                                        Chip {
                                            visible: root.shownList !== null && root.shownList.items.length > 1
                                            icon: "shuffle"
                                            text: "Shuffle"
                                            onClicked: Playlists.play(root.openList, 0, true)
                                        }
                                        Item { Layout.fillWidth: true }
                                        BarButton { // delete: first click asks, second deletes
                                            implicitHeight: 26
                                            implicitWidth: root.confirmDelete ? delRow.implicitWidth + 18 : 26
                                            radius: 13
                                            color: root.confirmDelete ? Qt.alpha(Theme.red, 0.22) : "transparent"
                                            hoverColor: Qt.alpha(Theme.red, 0.2)
                                            onClicked: {
                                                if (root.confirmDelete) {
                                                    Playlists.remove(root.openList);
                                                    root.openList = "";
                                                } else {
                                                    root.confirmDelete = true;
                                                    unconfirm.restart();
                                                }
                                            }
                                            Timer { id: unconfirm; interval: 3000; onTriggered: root.confirmDelete = false }
                                            Row {
                                                id: delRow
                                                spacing: 4
                                                Icon { anchors.verticalCenter: parent.verticalCenter; text: "delete"; size: 15; color: root.confirmDelete ? Theme.red : Theme.subtext }
                                                Label { anchors.verticalCenter: parent.verticalCenter; visible: root.confirmDelete; text: "Delete playlist?"; font.pixelSize: 11; font.weight: Font.Bold; color: Theme.red }
                                            }
                                        }
                                    }
                                }
                            }

                            ListView {
                                id: songsOfList
                                property int dropTo: -1
                                Layout.fillWidth: true
                                implicitHeight: contentHeight
                        interactive: false // (the whole area scrolls)
                                clip: true
                                spacing: 1
                                boundsBehavior: Flickable.StopAtBounds
                                            model: root.shownList ? root.shownList.items : []
                                delegate: SongRow {
                                    id: it
                                    required property var modelData
                                    required property int index
                                    readonly property bool playingNow: MusicPlayer.running && MusicPlayer.currentPath === modelData.src
                                    width: songsOfList.width - (songsOfList.contentHeight > songsOfList.height ? 8 : 0)
                                    list: songsOfList
                                    rowIndex: index
                                    draggable: true
                                    onReordered: (from, to) => Playlists.move(root.openList, from, to)
                                    highlighted: playingNow
                                    thumb: modelData.thumb
                                    icon: playingNow ? "graphic_eq" : modelData.kind === "yt" ? "smart_display" : "music_note"
                                    iconColor: playingNow ? Theme.accent : Theme.subtext
                                    title: modelData.title
                                    titleColor: playingNow ? Theme.accent : Theme.text
                                    subtitle: [modelData.artist, modelData.duration > 0 ? Players.time(modelData.duration) : ""].filter(x => x).join("  ·  ")
                                    onClicked: Playlists.play(root.openList, index, false)
                                    IconButton { visible: it.hovered; icon: "close"; danger: true; onClicked: Playlists.removeItem(root.openList, it.index) }
                                }
                            }

                            Hint {
                                visible: root.shownList !== null && root.shownList.items.length === 0
                                text: "Empty for now.\nAdd songs with ＋ in Discover or Your music, or Save on the player."
                            }
                            Hint {
                                visible: root.shownList !== null && root.shownList.items.length > 1
                                Layout.topMargin: 0
                                text: "Click a song to play from there  ·  drag ⠿ to reorder"
                                font.pixelSize: 10
                            }
                        }

                        // ================= Radio =================
                        GridLayout {
                            visible: root.view === "" && root.tab === "radio"
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: 8
                            rowSpacing: 8

                            Repeater {
                                model: MusicPlayer.stations
                                delegate: Rectangle {
                                    id: tile
                                    required property var modelData
                                    readonly property bool onAir: !modelData.mine && MusicPlayer.running && MusicPlayer.source === modelData.label + " radio"
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    Layout.maximumWidth: (contentCol.width - 8) / 2
                                    // as tall as fills the area (rows of two, 8 px apart): no empty space under them
                                    implicitHeight: Math.max(52, Math.floor((area.areaHeight - 6 - 8 * (Math.ceil(MusicPlayer.stations.length / 2) - 1)) / Math.ceil(MusicPlayer.stations.length / 2)))
                                    radius: 12
                                    color: tile.onAir ? Qt.alpha(Theme.accent, 0.12) : tileArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.045)
                                    border.width: 1
                                    border.color: tile.onAir ? Qt.alpha(Theme.accent, 0.45) : "transparent"

                                    RowLayout {
                                        anchors { fill: parent; leftMargin: 12; rightMargin: 10 }
                                        spacing: 10
                                        Rectangle {
                                            implicitWidth: 38
                                            implicitHeight: 38
                                            radius: 19
                                            color: tile.modelData.mine ? Qt.alpha(Theme.accent2, 0.18) : Qt.alpha(Theme.accent, 0.16)
                                            Icon { anchors.centerIn: parent; text: tile.onAir ? "graphic_eq" : tile.modelData.icon; size: 20; fill: true; color: tile.modelData.mine ? Theme.accent2 : Theme.accent }
                                        }
                                        Label { Layout.fillWidth: true; elide: Text.ElideRight; text: tile.modelData.label; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Icon { visible: tileArea.containsMouse && !tile.onAir; text: "play_arrow"; size: 18; color: Theme.text }
                                    }
                                    MouseArea {
                                        id: tileArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: tile.modelData.mine ? MusicPlayer.shuffleMusic() : MusicPlayer.stream(tile.modelData)
                                    }
                                }
                            }

                        }

                        // ================= Sounds: nature sounds to mix (Ambient.qml) =================
                        ColumnLayout {
                            visible: root.view === "" && root.tab === "sounds"
                            Layout.fillWidth: true
                            spacing: 10


                            // Ready-made mixes: a row that scrolls sideways (drag it, or the mouse wheel over it); no


                            // scrollbar, a soft fade at the edges says there's more


                            Item {


                                Layout.fillWidth: true


                                implicitHeight: 28


                                Flickable {


                                    id: presetRow


                                    anchors.fill: parent


                                    contentWidth: presetChips.implicitWidth


                                    flickableDirection: Flickable.HorizontalFlick


                                    boundsBehavior: Flickable.StopAtBounds


                                    clip: true


                                    Row {


                                        id: presetChips


                                        spacing: 6


                                        Repeater {


                                            model: Ambient.presets


                                            delegate: PresetChip {


                                                required property var modelData


                                                text: modelData.label


                                                selected: Ambient.presetOn(modelData) // on: click again to stop it


                                                onTapped: Ambient.togglePreset(modelData)


                                            }


                                        }


                                    }


                                    WheelHandler { // the wheel (up / down, or sideways) moves the row sideways


                                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad


                                        onWheel: event => {


                                            const d = (Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? event.angleDelta.x : event.angleDelta.y) * 0.38; // ~45 px a notch


                                            presetRow.contentX = Math.max(0, Math.min(presetRow.contentWidth - presetRow.width, presetRow.contentX - d));


                                        }


                                    }


                                    MouseArea { // middle button: grab and pull the row (left clicks go through to the chips)


                                        anchors.fill: parent


                                        acceptedButtons: Qt.MiddleButton


                                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.ArrowCursor


                                        property real fromX: 0


                                        property real fromContent: 0


                                        onPressed: mouse => { fromX = mapToItem(null, mouse.x, 0).x; fromContent = presetRow.contentX; }


                                        onPositionChanged: mouse => {


                                            const dx = mapToItem(null, mouse.x, 0).x - fromX;


                                            presetRow.contentX = Math.max(0, Math.min(presetRow.contentWidth - presetRow.width, fromContent - dx));


                                        }


                                    }


                                    Behavior on contentX { enabled: !presetRow.dragging && !presetRow.flicking; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }


                                }


                                Rectangle { // fades: more to the left / right


                                    visible: presetRow.contentX > 2


                                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }


                                    width: 26


                                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(0.075, 0.075, 0.115, 1) } GradientStop { position: 1; color: Qt.rgba(0.075, 0.075, 0.115, 0) } }


                                }


                                Rectangle {


                                    visible: presetRow.contentX < presetRow.contentWidth - presetRow.width - 2


                                    anchors { right: parent.right; top: parent.top; bottom: parent.bottom }


                                    width: 26


                                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(0.075, 0.075, 0.115, 0) } GradientStop { position: 1; color: Qt.rgba(0.075, 0.075, 0.115, 1) } }


                                }


                            }

                            // Pads: two rows of five, each sound in its own colour. Click: on / off; on, it
                            // glows and has a volume bar (drag it, or the wheel)
                            GridLayout {
                                Layout.fillWidth: true
                                columns: 5
                                columnSpacing: 8
                                rowSpacing: 8
                                Repeater {
                                    model: Ambient.sounds
                                    delegate: Rectangle {
                                        id: pad
                                        required property var modelData
                                        readonly property bool on: Ambient.playing[modelData.id] === true
                                        readonly property color tint: Theme.accent // one colour for all: calm, like the rest of the panel
                                        Layout.fillWidth: true
                                        Layout.preferredWidth: 1
                                        Layout.maximumWidth: (contentCol.width - 32) / 5
                                        // the two rows fill the area (under the presets, over "All sounds")
                                        implicitHeight: Math.max(100, Math.floor((area.areaHeight - 4 - 26 - 10 - 8 - 10 - 28 - 8) / 2))
                                        radius: 14
                                        color: on ? Qt.alpha(tint, padArea.containsMouse ? 0.3 : 0.22) : padArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.04)
                                        border.width: 1
                                        border.color: on ? Qt.alpha(tint, 0.6) : "transparent"
                                        Behavior on color { ColorAnimation { duration: 160 } }
                                        // on / off: only a real click (pressing and dragging doesn't switch it)
                                        Item {
                                            id: padArea
                                            readonly property bool containsMouse: padHover.hovered
                                            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: padBar.top }
                                            HoverHandler { id: padHover; cursorShape: Qt.PointingHandCursor }
                                            TapHandler {
                                                acceptedButtons: Qt.LeftButton
                                                gesturePolicy: TapHandler.DragThreshold
                                                onTapped: Ambient.toggle(pad.modelData.id)
                                            }
                                        }
                                        Column {
                                            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: Math.max(10, (pad.height - 100) / 2) }
                                            spacing: 6
                                            Rectangle {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                width: 38
                                                height: 38
                                                radius: 19
                                                color: pad.on ? pad.tint : Qt.rgba(1, 1, 1, 0.07)
                                                Behavior on color { ColorAnimation { duration: 160 } }
                                                Icon { anchors.centerIn: parent; text: pad.modelData.icon; size: 20; color: pad.on ? "#11111b" : Theme.subtext }
                                            }
                                            Label {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: pad.modelData.label
                                                font.pixelSize: 11
                                                font.weight: pad.on ? Font.DemiBold : Font.Normal
                                                color: pad.on ? Theme.text : Theme.subtext
                                            }
                                            Label { // its exact volume while it plays
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: pad.on ? Math.round(Ambient.level(pad.modelData.id) * 100) + "%" : "off"
                                                font.pixelSize: 10
                                                font.features: { "tnum": 1 }
                                                color: pad.on ? Theme.accent : Theme.dim
                                            }
                                        }
                                        Icon { // being saved for offline use
                                            visible: Ambient.fetching[pad.modelData.id] === true
                                            anchors { right: parent.right; top: parent.top; margins: 6 }
                                            text: "progress_activity"
                                            size: 12
                                            color: Theme.subtext
                                            RotationAnimation on rotation { running: parent.visible; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                                        }
                                        PlayerBar {
                                            id: padBar
                                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 10; rightMargin: 10; bottomMargin: 8 }
                                            opacity: pad.on ? 1 : 0
                                            enabled: pad.on
                                            wheel: pad.on // over a stopped pad the wheel scrolls (never starts it)
                                            tint: pad.tint
                                            value: Ambient.level(pad.modelData.id)
                                            onMoved: v => Ambient.setLevel(pad.modelData.id, v)
                                            Behavior on opacity { NumberAnimation { duration: 160 } }
                                        }
                                    }
                                }
                            }

                            RowLayout { // all of them together: volume, and Resume / Stop all

                                Layout.fillWidth: true

                                Layout.topMargin: 2

                                spacing: 10

                                Icon { text: "tune"; size: 18; color: Theme.subtext }

                                Label { text: "All sounds"; font.pixelSize: 12; color: Theme.subtext }

                                PlayerBar {

                                    value: Ambient.master

                                    onMoved: v => Ambient.setMaster(v)

                                }

                                Label { Layout.preferredWidth: 34; horizontalAlignment: Text.AlignRight; text: Math.round(Ambient.master * 100) + "%"; font.pixelSize: 11; color: Theme.subtext; font.features: { "tnum": 1 } }

                                Item { // always this wide, so the volume bar never changes size

                                    Layout.preferredWidth: 60

                                    implicitHeight: 26

                                    Row {

                                        anchors.right: parent.right

                                        anchors.verticalCenter: parent.verticalCenter

                                        spacing: 4

                                        IconButton {

                                            visible: Ambient.paused

                                            implicitWidth: 26

                                            implicitHeight: 26

                                            radius: 13

                                            icon: "play_arrow"

                                            tint: Theme.accent

                                            tip: "Resume the sounds"

                                            onClicked: Ambient.resumeAll()

                                        }

                                        IconButton {

                                            visible: Ambient.active

                                            implicitWidth: 26

                                            implicitHeight: 26

                                            radius: 13

                                            icon: "stop"

                                            tint: Theme.red

                                            danger: true

                                            tip: "Stop all sounds"

                                            onClicked: Ambient.stopAll()

                                        }

                                    }

                                }

                            }
                        }

                        // ================= Queue (the built-in player's list) =================
                        ColumnLayout {
                            visible: root.view === "queue"
                            Layout.fillWidth: true
                            spacing: 8

                            Header {
                                back: true
                                onBackClicked: root.view = ""
                                title: "Queue"
                                subtitle: !root.queueUsable ? "Nothing lined up"
                                    : (MusicPlayer.source ? "From " + MusicPlayer.source + "  ·  " : "") + (root.upNext === 1 ? "1 song next" : root.upNext + " songs next")
                                Chip { visible: root.upNext > 0; icon: "clear_all"; text: "Clear next"; onClicked: MusicPlayer.clearUpNext() }
                            }

                            // One list: what played (grey, above), what plays now (highlighted), what's next.
                            // It opens on the song playing; scroll up for what came before.
                            Label {
                                visible: root.queueUsable && root.upNext > 1
                                text: "Click a song to play it  ·  ⤒ plays it next  ·  drag ⠿ to move"
                                font.pixelSize: 10
                                color: Theme.subtext
                            }
                            ListView {
                                id: queueList
                                property int dropTo: -1
                                readonly property int pos: MusicPlayer.playlistPos
                                visible: root.queueUsable && root.view === "queue"
                                Layout.fillWidth: true
                                // the rest of the area; it scrolls itself (the area doesn't: one scroll)
                                implicitHeight: Math.max(90, area.areaHeight - 4 - y)
                                clip: true
                                spacing: 1
                                boundsBehavior: Flickable.StopAtBounds
                                interactive: dropTo < 0
                                reuseItems: true
                                cacheBuffer: 300
                                // only rows in view are made, and nothing while hidden (the queue can be 1000+ songs)
                                model: queueModel
                                // other rows slide aside while one is dragged
                                displaced: Transition { NumberAnimation { properties: "y"; duration: 170; easing.type: Easing.OutCubic } }
                                move: Transition { NumberAnimation { properties: "y"; duration: 170; easing.type: Easing.OutCubic } }
                                QQC.ScrollBar.vertical: ThinScroll {}
                                // the song playing near the top, with the one before it showing above; after you
                                // scroll away it stays put, and "Now playing" brings you back
                                property bool away: false
                                onMovementStarted: away = true
                                function showNow() {
                                    away = false;
                                    positionViewAtIndex(Math.max(0, pos - 1), ListView.Beginning);
                                }
                                onVisibleChanged: if (visible) Qt.callLater(showNow)
                                onPosChanged: if (visible && !away) Qt.callLater(showNow)
                                delegate: SongRow {
                                    id: qRow
                                    required property string qTitle
                                    required property string qArtist
                                    required property string qThumb
                                    required property string qFile
                                    required property int index
                                    readonly property var modelData: ({ title: qTitle, artist: qArtist, thumb: qThumb, file: qFile })
                                    readonly property bool played: index < queueList.pos
                                    readonly property bool now: index === queueList.pos
                                    width: queueList.width - 12
                                    opacity: played && !qRow.hovered ? 0.4 : 1
                                    list: queueList
                                    rowIndex: index
                                    draggable: index > queueList.pos
                                    live: true
                                    onDragStart: from => { root.queueDragging = true; root.dragFrom = from; }
                                    onDragMove: (from, to) => {
                                        const t = Math.max(queueList.pos + 1, to); // only among what's next
                                        if (t !== from)
                                            queueModel.move(from, t, 1);
                                    }
                                    onDragDone: {
                                        const to = qRow.index;
                                        root.queueDragging = false;
                                        if (to !== root.dragFrom)
                                            MusicPlayer.moveTo(root.dragFrom, to);
                                    }
                                    highlighted: now
                                    tile: true
                                    thumb: modelData.thumb || ""
                                    icon: now ? "graphic_eq" : played ? "check" : "music_note"
                                    iconColor: now ? Theme.accent : Theme.subtext
                                    title: modelData.title
                                    titleColor: now ? Theme.accent : Theme.text
                                    subtitle: [now ? "Now playing" : index === queueList.pos + 1 ? "Next" : played ? "Played" : "", modelData.artist].filter(x => x).join("  ·  ")
                                    onClicked: if (!now) MusicPlayer.jumpTo(index)
                                    IconButton { visible: qRow.hovered && qRow.index > queueList.pos + 1; icon: "vertical_align_top"; tip: "Play next"; onClicked: MusicPlayer.moveToNext(qRow.index) }
                                    IconButton { id: qAdd; visible: qRow.hovered && qRow.modelData.file !== ""; icon: "playlist_add"; onClicked: root.openAddMenu({ src: qRow.modelData.file, kind: qRow.modelData.file.startsWith("/") ? "local" : "yt", title: qRow.modelData.title, artist: qRow.modelData.artist, thumb: qRow.modelData.thumb }, qAdd) }
                                    IconButton { visible: qRow.hovered && !qRow.now; icon: "close"; danger: true; tip: "Remove from the queue"; onClicked: MusicPlayer.removeAt(qRow.index) }
                                }
                            }

                            BackPill { // over the bottom of the queue list
                                parent: queueList
                                visible: queueList.away && queueList.visible
                                icon: "graphic_eq"
                                text: "Now playing"
                                onClicked: queueList.showNow()
                            }

                            // Empty: what the queue is, and where to find something
                            ColumnLayout {
                                visible: !root.queueUsable
                                Layout.fillWidth: true
                                Layout.topMargin: 16
                                spacing: 10
                                Icon { Layout.alignment: Qt.AlignHCenter; text: "queue_music"; size: 34; color: Theme.dim }
                                Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.Wrap
                                    text: MusicPlayer.isLive ? "The radio plays on its own.\nLine up songs to switch to them."
                                        : "The queue is what plays next.\nHover any song and press ≡ to line it up."
                                    font.pixelSize: 12
                                    color: Theme.subtext
                                }
                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 8
                                    Chip { icon: "search"; text: "Search"; onClicked: { root.view = ""; root.tab = "discover"; } }
                                    Chip { icon: "library_music"; text: "Your music"; onClicked: { root.view = ""; root.tab = "library"; root.libView = "music"; } }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    function seekTo(t) {
        if (!player || !player.canSeek)
            return;
        if (player.seekTo)
            player.seekTo(t);
        else
            player.position = t;
    }

    property string folder: "" // "" = folder list; "*" = all songs; otherwise a folder name
    property string libQuery: ""
    readonly property var libResults: MusicPlayer.searchLibrary(libQuery)
    readonly property bool libSearching: libQuery.trim() !== ""
    // folders and their songs: one colour, the theme's (calm and predictable)
    function folderHue(name) {
        return Theme.accent;
    }
    readonly property bool libSongsMode: folder !== "" || libSearching // a folder's songs / the search, not the folders
    readonly property var folderSongs: libSearching ? libResults : folder === "" ? [] : MusicPlayer.songsIn(folder)
    function playSong(index) {
        if (libSearching)
            MusicPlayer.playSongs("Search: " + libQuery.trim(), libResults, index);
        else
            MusicPlayer.playFolder(folder, index);
    }

    property string openList: "" // id of the playlist being looked at ("" = all playlists)
    readonly property var shownList: Playlists.find(openList)
    property bool confirmDelete: false
    property bool renaming: false
    property bool naming: false // the "New playlist" card is a name field
    onOpenListChanged: {
        confirmDelete = false;
        renaming = false;
    }

    property bool showPlayed: false
    readonly property int upNext: Math.max(0, MusicPlayer.queue.length - MusicPlayer.playlistPos - 1)
    readonly property bool queueUsable: MusicPlayer.connected && !MusicPlayer.isLive && MusicPlayer.queue.length > 0
    readonly property var nowItem: queueUsable ? MusicPlayer.queue[MusicPlayer.playlistPos] || null : null

    // The queue view's rows: a ListModel kept in step with the player's queue. A drag moves the row
    // in it right away (smooth); when mpv then reports the new order it already matches, so nothing
    // is rebuilt (that rebuild was the "teleport"). Only kept up while the queue view is open.
    ListModel { id: queueModel }
    property bool queueDragging: false
    property int dragFrom: -1
    function syncQueue() {
        if (queueDragging || view !== "queue")
            return;
        const q = MusicPlayer.queue;
        let same = queueModel.count === q.length;
        for (let i = 0; same && i < q.length; i++)
            same = queueModel.get(i).qFile === q[i].file;
        if (same) {
            for (let i = 0; i < q.length; i++) {
                const m = queueModel.get(i);
                if (m.qTitle !== q[i].title || m.qThumb !== (q[i].thumb || ""))
                    queueModel.set(i, { qTitle: q[i].title, qArtist: q[i].artist || "", qThumb: q[i].thumb || "", qFile: q[i].file });
            }
            return;
        }
        queueModel.clear();
        for (const e of q)
            queueModel.append({ qTitle: e.title, qArtist: e.artist || "", qThumb: e.thumb || "", qFile: e.file });
    }
    Connections {
        target: MusicPlayer
        function onQueueChanged() { root.syncQueue(); }
    }
    onQueueDraggingChanged: if (!queueDragging) Qt.callLater(syncQueue)


    onTabChanged: contentFlick.contentY = 0
    onViewChanged: {
        contentFlick.contentY = 0;
        if (view === "queue")
            syncQueue();
    }

    // ================= "Add to playlist" menu =================
    property var adding: null // the song being added
    function openAddMenu(song, anchor) {
        // the same button again: close it (a press on its own button doesn't count as "outside")
        if (addMenu.opened && addMenu.parent === anchor) {
            addMenu.close();
            return;
        }
        adding = song;
        addMenu.parent = anchor;
        addMenu.x = Math.round((anchor.width - addMenu.width) / 2); // centred under the button
        addMenu.y = anchor.height + 6;
        addName.text = "";
        addMenu.open();
    }

    QQC.Popup {
        id: addMenu
        property bool naming: false
        width: 270
        padding: 8
        closePolicy: QQC.Popup.CloseOnEscape | QQC.Popup.CloseOnPressOutsideParent
        onOpened: naming = false
        background: Rectangle {
            radius: 14
            color: Qt.rgba(0.11, 0.11, 0.16, 0.99)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.1)
        }
        contentItem: ColumnLayout {
            spacing: 4

            // the song you're saving
            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 4
                Layout.bottomMargin: 6
                spacing: 10
                ClippingRectangle {
                    implicitWidth: 38
                    implicitHeight: 38
                    radius: 8
                    color: Qt.rgba(1, 1, 1, 0.07)
                    Image { anchors.fill: parent; source: root.adding ? root.adding.thumb || "" : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 100 }
                    Icon { anchors.centerIn: parent; visible: !root.adding || !root.adding.thumb; text: "music_note"; size: 18; color: Theme.subtext }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Label { text: "Save to a playlist"; font.pixelSize: 10; color: Theme.subtext }
                    Label { Layout.fillWidth: true; elide: Text.ElideRight; text: root.adding ? root.adding.title || "" : ""; font.pixelSize: 12; font.weight: Font.DemiBold }
                }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }

            // your playlists: ✓ = the song is in it (click again to take it out)
            Repeater {
                model: Playlists.lists
                delegate: Rectangle {
                    id: target
                    required property var modelData
                    readonly property bool inIt: root.adding !== null && Playlists.has(modelData.id, root.adding)
                    readonly property string cover: Playlists.cover(modelData)
                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: 8
                    color: tArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                    MouseArea {
                        id: tArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const added = Playlists.toggle(target.modelData.id, root.adding);
                            root.say(added ? "Added to " + target.modelData.name : "Removed from " + target.modelData.name);
                            if (added)
                                addMenu.close();
                        }
                    }
                    RowLayout {
                        anchors { fill: parent; leftMargin: 6; rightMargin: 8 }
                        spacing: 10
                        ClippingRectangle {
                            implicitWidth: 28
                            implicitHeight: 28
                            radius: 6
                            color: Qt.alpha(Theme.accent, 0.18)
                            Image { anchors.fill: parent; visible: target.cover !== ""; source: target.cover; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 80 }
                            Icon { anchors.centerIn: parent; visible: target.cover === ""; text: "queue_music"; size: 15; color: Theme.accent }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: target.modelData.name; font.pixelSize: 12 }
                            Label { text: target.inIt ? "In it  ·  click to remove" : (target.modelData.items.length === 1 ? "1 song" : target.modelData.items.length + " songs"); font.pixelSize: 10; color: target.inIt ? Theme.accent : Theme.subtext }
                        }
                        Rectangle {
                            implicitWidth: 20
                            implicitHeight: 20
                            radius: 10
                            color: target.inIt ? Theme.accent : "transparent"
                            border.width: target.inIt ? 0 : 1
                            border.color: Qt.rgba(1, 1, 1, 0.25)
                            Icon { anchors.centerIn: parent; visible: target.inIt; text: "check"; size: 14; color: Theme.accentText }
                        }
                    }
                }
            }

            Label {
                visible: Playlists.lists.length === 0
                Layout.fillWidth: true
                Layout.margins: 6
                wrapMode: Text.Wrap
                text: "No playlists yet: make the first one."
                font.pixelSize: 11
                color: Theme.subtext
            }

            // a new playlist with this song
            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 2
                implicitHeight: 36
                radius: 8
                color: addMenu.naming ? Qt.rgba(1, 1, 1, 0.05) : newArea2.containsMouse ? Qt.alpha(Theme.accent, 0.14) : "transparent"
                border.width: addMenu.naming ? 1 : 0
                border.color: Qt.alpha(Theme.accent, 0.5)
                MouseArea {
                    id: newArea2
                    anchors.fill: parent
                    visible: !addMenu.naming
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        addMenu.naming = true;
                        addName.text = "";
                        addName.forceActiveFocus();
                    }
                }
                RowLayout {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    spacing: 10
                    Icon { text: "add"; size: 18; color: Theme.accent }
                    Label { visible: !addMenu.naming; Layout.fillWidth: true; text: "New playlist"; font.pixelSize: 12; font.weight: Font.DemiBold; color: Theme.accent }
                    TextInput {
                        id: addName
                        visible: addMenu.naming
                        Layout.fillWidth: true
                        font.family: Theme.font
                        font.pixelSize: 12
                        color: Theme.text
                        clip: true
                        onAccepted: {
                            if (text.trim() === "")
                                return;
                            Playlists.add(Playlists.create(text), root.adding);
                            root.say("Added to " + text.trim());
                            addMenu.close();
                        }
                        Keys.onEscapePressed: addMenu.naming = false
                        Label { visible: addName.text === ""; anchors.verticalCenter: parent.verticalCenter; text: "Name, then Enter"; font.pixelSize: 12; color: Theme.subtext }
                    }
                }
            }
        }
    }

    // A short confirmation ("Added to Chill", "Added to queue") at the bottom of the panel
    property string toast: ""
    function say(text) {
        toast = text;
        toastPopup.open();
        toastTimer.restart();
    }
    Timer { id: toastTimer; interval: 1800; onTriggered: toastPopup.close() }
    QQC.Popup {
        id: toastPopup
        parent: rightCol
        x: (rightCol.width - width) / 2
        y: rightCol.height - height - 6
        padding: 0
        closePolicy: QQC.Popup.NoAutoClose
        background: Rectangle { radius: 14; color: Qt.rgba(0.13, 0.13, 0.19, 0.98); border.width: 1; border.color: Qt.alpha(Theme.accent, 0.4) }
        contentItem: Row {
            padding: 8
            leftPadding: 12
            rightPadding: 14
            spacing: 6
            Icon { anchors.verticalCenter: parent.verticalCenter; text: "check_circle"; size: 16; fill: true; color: Theme.accent }
            Label { anchors.verticalCenter: parent.verticalCenter; text: root.toast; font.pixelSize: 12 }
        }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140 } }
        exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 200 } }
    }

    // ================= Pieces =================
    component Line: Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: Theme.border
    }

    component Hint: Label {
        Layout.fillWidth: true
        Layout.topMargin: 6
        Layout.bottomMargin: 6
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        lineHeight: 1.2
        font.pixelSize: 11
        color: Theme.subtext
    }

    // Round control button: the big one is play / pause; small ones (shuffle, repeat) get a dot when on
    component Ctl: Item {
        id: ctl
        property string icon
        property bool big: false
        property bool small: false
        property bool on: false
        signal clicked
        implicitWidth: big ? 54 : small ? 34 : 42
        implicitHeight: implicitWidth
        opacity: enabled ? 1 : 0.35
        Rectangle {
            anchors.centerIn: parent
            width: parent.width
            height: parent.height
            radius: width / 2
            color: ctl.big ? (ctlArea.containsMouse ? Qt.lighter(Theme.accent, 1.1) : Theme.accent) : ctlArea.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
            scale: ctlArea.pressed ? 0.92 : ctlArea.containsMouse && ctl.big ? 1.05 : 1
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 120 } }
            Icon {
                anchors.centerIn: parent
                text: ctl.icon
                size: ctl.big ? 30 : ctl.small ? 20 : 27
                // (outline: this icon font draws filled triangles with stray lines)
                color: ctl.big ? Theme.accentText : ctl.on ? Theme.accent : ctl.small ? Theme.subtext : Theme.text
            }
        }
        Rectangle { // "on" dot
            visible: ctl.on
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 1 }
            width: 4
            height: 4
            radius: 2
            color: Theme.accent
        }
        MouseArea {
            id: ctlArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: ctl.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: ctl.clicked()
        }
        Tip {
            target: ctl
            show: ctlArea.containsMouse
            text: ({ "shuffle": "Shuffle", "replay_10": "Back 10 seconds", "skip_previous": "Previous",
                "pause": "Pause", "play_arrow": "Play", "skip_next": "Next", "forward_10": "Forward 10 seconds",
                "repeat": "Repeat", "repeat_one": "Repeat this song" })[ctl.icon] || ""
        }
    }

    // Seek / volume bar: thin, a bit thicker under the mouse, a knob while you're on it.
    // Click / drag to set it; the mouse wheel moves it by `step` (5% unless told otherwise)
    component PlayerBar: Item {
        id: pb
        property real value: 0
        property real step: 0.05
        property bool wheel: true // off in scrolling lists: the wheel scrolls the list instead
        property color tint: Theme.accent
        signal moved(real value)
        readonly property bool hot: pbArea.containsMouse || pbArea.pressed
        Layout.fillWidth: true
        implicitHeight: 16
        Rectangle {
            id: pbTrack
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: pb.hot ? 6 : 4
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.12)
            Behavior on height { NumberAnimation { duration: 120 } }
            Rectangle {
                width: Math.max(parent.height, parent.width * Math.min(1, Math.max(0, pb.value)))
                height: parent.height
                radius: parent.radius
                color: pb.hot ? pb.tint : Qt.alpha(pb.tint, 0.85)
            }
        }
        Rectangle { // knob
            x: Math.min(pb.width - width, Math.max(0, pb.width * Math.min(1, pb.value) - width / 2))
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            radius: 7
            color: "white"
            opacity: pb.hot ? 1 : 0
            scale: pb.hot ? 1 : 0.5
            Behavior on opacity { NumberAnimation { duration: 120 } }
            Behavior on scale { NumberAnimation { duration: 120 } }
        }
        MouseArea {
            id: pbArea
            anchors.fill: parent
            anchors.topMargin: -4
            anchors.bottomMargin: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            preventStealing: true
            function set(mx) { pb.moved(Math.max(0, Math.min(1, mx / pb.width))); }
            onPressed: mouse => set(mouse.x)
            onPositionChanged: mouse => { if (pressed) set(mouse.x); }
            onWheel: wheel => {
                if (!pb.wheel) {
                    wheel.accepted = false;
                    return;
                }
                const notches = wheel.angleDelta.y / 120 || wheel.angleDelta.x / 120;
                pb.moved(Math.max(0, Math.min(1, pb.value + notches * pb.step)));
            }
        }
    }

    // Two-way switch (a smaller version of the tabs)
    component Switch2: Rectangle {
        id: sw
        property var options: []
        property string current
        signal picked(string id)
        readonly property int pos: Math.max(0, options.findIndex(o => o.id === sw.current))
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: 240
        implicitHeight: 30
        radius: 15
        color: Qt.rgba(1, 1, 1, 0.05)
        Rectangle {
            x: 3 + sw.pos * (sw.width - 6) / sw.options.length
            y: 3
            width: (sw.width - 6) / sw.options.length
            height: parent.height - 6
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.1)
            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }
        Row {
            anchors { fill: parent; margins: 3 }
            Repeater {
                model: sw.options
                delegate: MouseArea {
                    required property var modelData
                    width: (sw.width - 6) / sw.options.length
                    height: sw.height - 6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sw.picked(modelData.id)
                    Label {
                        anchors.centerIn: parent
                        text: modelData.label
                        font.pixelSize: 11
                        font.weight: sw.current === modelData.id ? Font.DemiBold : Font.Normal
                        color: sw.current === modelData.id ? Theme.text : Theme.subtext
                    }
                }
            }
        }
    }

    // Thin, quiet scrollbar for the lists
    component ThinScroll: QQC.ScrollBar {
        policy: QQC.ScrollBar.AsNeeded
        visible: size < 1 // nothing to scroll: no line
        width: 6
        padding: 0
        background: Item {}
        contentItem: Rectangle {
            implicitWidth: 4
            radius: 2
            color: Qt.rgba(1, 1, 1, parent && parent.pressed ? 0.35 : 0.18)
        }
    }

    // A small pill at the bottom of a list: "back to where it plays"
    component BackPill: Rectangle {
        id: bp
        property string icon
        property string text
        signal clicked
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
        z: 5
        implicitWidth: bpRow.implicitWidth + 22
        implicitHeight: 28
        radius: 14
        color: bpArea.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
        MouseArea { id: bpArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bp.clicked() }
        Row {
            id: bpRow
            anchors.centerIn: parent
            spacing: 5
            Icon { anchors.verticalCenter: parent.verticalCenter; text: bp.icon; size: 15; color: Theme.accentText }
            Label { anchors.verticalCenter: parent.verticalCenter; text: bp.text; font.pixelSize: 11; font.weight: Font.DemiBold; color: Theme.accentText }
        }
    }

    // A big button: icon in a circle · title / note (Play all, Shuffle all)
    component BigButton: Rectangle {
        id: bb
        property string icon
        property string title
        property string note
        property bool filled: false
        signal clicked
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 54
        radius: 14
        color: filled ? (bbArea.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent) : bbArea.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(1, 1, 1, 0.05)
        Behavior on color { ColorAnimation { duration: 120 } }
        MouseArea { id: bbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bb.clicked() }
        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            spacing: 10
            Rectangle {
                implicitWidth: 32
                implicitHeight: 32
                radius: 16
                color: bb.filled ? Qt.rgba(0, 0, 0, 0.15) : Qt.alpha(Theme.accent, 0.16)
                Icon { anchors.centerIn: parent; text: bb.icon; size: 18; color: bb.filled ? Theme.accentText : Theme.accent }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Label { text: bb.title; font.pixelSize: 13; font.weight: Font.Bold; color: bb.filled ? Theme.accentText : Theme.text }
                Label { text: bb.note; font.pixelSize: 10; color: bb.filled ? Qt.alpha(Theme.accentText, 0.7) : Theme.subtext }
            }
        }
    }

    // icon · title / note · its controls (a plain settings line)
    component SettingRow: RowLayout {
        id: sr
        property string icon
        property string title
        property string note
        default property alias controls: srControls.data
        Layout.fillWidth: true
        spacing: 10
        Icon { text: sr.icon; size: 18; color: Theme.subtext }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label { Layout.fillWidth: true; text: sr.title; font.pixelSize: 12 }
            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: sr.note; font.pixelSize: 10; color: Theme.subtext }
        }
        RowLayout { id: srControls; spacing: 4 }
    }

    // A labelled button on the player card (Queue · Lyrics · Save)
    component Action: Rectangle {
        id: act
        property string icon
        property string text
        property int count: 0
        property bool on: false
        signal clicked
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 32
        radius: 16
        color: on ? Qt.alpha(Theme.accent, 0.2) : actArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07)
        border.width: 1
        border.color: on ? Qt.alpha(Theme.accent, 0.45) : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }
        MouseArea { id: actArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: act.clicked() }
        Row {
            anchors.centerIn: parent
            spacing: 6
            Icon { anchors.verticalCenter: parent.verticalCenter; text: act.icon; size: 18; color: act.on ? Theme.accent : Theme.text }
            Label { anchors.verticalCenter: parent.verticalCenter; text: act.text; font.pixelSize: 12; font.weight: Font.Medium; color: act.on ? Theme.accent : Theme.text }
            Rectangle {
                visible: act.count > 0
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(16, actCount.implicitWidth + 8)
                height: 16
                radius: 8
                color: act.on ? Theme.accent : Qt.rgba(1, 1, 1, 0.16)
                Label { id: actCount; anchors.centerIn: parent; text: act.count; font.pixelSize: 9; font.weight: Font.Bold; color: act.on ? Theme.accentText : Theme.text }
            }
        }
    }

    // Small round icon button (row actions)
    component IconButton: BarButton {
        id: ib
        property string icon
        property color tint: Theme.subtext
        property bool danger: false
        // what it does, shown after a moment under the mouse (a default from the icon)
        property string tip: ({
            "queue_music": "Add to queue", "playlist_add": "Add to playlist", "close": "Remove",
            "arrow_back": "Back", "folder_open": "Open the folder", "shuffle": "Shuffle", "play_arrow": "Play",
            "arrow_upward": "Move up", "arrow_downward": "Move down", "stop": "Stop", "edit": "Rename",
            "download": "Download", "open_in_new": "Open in the browser"
        })[icon] || ""
        implicitWidth: 28
        implicitHeight: 28
        radius: 14
        hoverColor: danger ? Qt.alpha(Theme.red, 0.2) : Qt.rgba(1, 1, 1, 0.1)
        Icon { text: ib.icon; size: 18; color: ib.tint }
        HoverHandler { id: ibHover }
        Tip { target: ib; show: ibHover.hovered; text: ib.tip }
    }

    // A small label over a button after a moment under the mouse. It's a popup, so lists that clip
    // their rows can't cut it off.
    component Tip: QQC.ToolTip {
        id: tip
        property Item target: null
        property bool show: false
        parent: target
        visible: show && text !== ""
        delay: 550
        timeout: 4000
        y: -implicitHeight - 6
        x: target ? (target.width - implicitWidth) / 2 : 0
        padding: 0
        topPadding: 4
        bottomPadding: 4
        leftPadding: 9
        rightPadding: 9
        background: Rectangle {
            radius: 7
            color: Qt.rgba(0.13, 0.13, 0.19, 0.98)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.1)
        }
        contentItem: Label {
            text: tip.text
            font.pixelSize: 11
            color: Theme.text
        }
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 110 } }
        exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 80 } }
    }

    // A preset in the sideways row: only a left tap toggles it; a drag, the wheel or the middle
    // button pass on to the row (a normal button would keep them)
    component PresetChip: Rectangle {
        id: pc
        property string text
        property bool selected: false
        signal tapped
        implicitWidth: pcLabel.implicitWidth + 22
        implicitHeight: 26
        radius: 13
        color: selected ? Qt.alpha(Theme.accent, pcHover.hovered ? 0.28 : 0.18) : Qt.rgba(1, 1, 1, pcHover.hovered ? 0.11 : 0.06)
        Behavior on color { ColorAnimation { duration: 120 } }
        Label { id: pcLabel; anchors.centerIn: parent; text: pc.text; font.pixelSize: 11; color: pc.selected ? Theme.accent : Theme.text }
        HoverHandler { id: pcHover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            acceptedButtons: Qt.LeftButton
            gesturePolicy: TapHandler.DragThreshold
            onTapped: pc.tapped()
        }
    }

    // Small rounded button with an icon and a word
    component Chip: BarButton {
        id: chip
        property string icon
        property string text
        property bool selected: false
        property color tint: Theme.accent
        implicitHeight: 26
        implicitWidth: chipRow.implicitWidth + 18
        radius: 13
        color: selected ? Qt.alpha(tint, 0.18) : Qt.rgba(1, 1, 1, 0.06)
        hoverColor: selected ? Qt.alpha(tint, 0.28) : Qt.rgba(1, 1, 1, 0.11)
        Row {
            id: chipRow
            spacing: 4
            Icon { anchors.verticalCenter: parent.verticalCenter; visible: chip.icon !== ""; text: chip.icon; size: 16; color: chip.selected || chip.tint !== Theme.accent ? chip.tint : Theme.subtext }
            Label { anchors.verticalCenter: parent.verticalCenter; text: chip.text; font.pixelSize: 11; color: chip.selected || chip.tint !== Theme.accent ? chip.tint : Theme.text }
        }
    }

    // Title row of a list: ← back · title / subtitle · its buttons
    component Header: RowLayout {
        id: hd
        property bool back: false
        property string title
        property string subtitle
        default property alias buttons: hdButtons.data
        signal backClicked
        Layout.fillWidth: true
        Layout.topMargin: 2
        spacing: 6
        IconButton { visible: hd.back; icon: "arrow_back"; onClicked: hd.backClicked() }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: hd.title; font.pixelSize: 13; font.weight: Font.DemiBold }
            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: hd.subtitle; font.pixelSize: 10; color: Theme.subtext }
        }
        RowLayout { id: hdButtons; spacing: 4 }
    }

    // Rounded text field: icon (spins while busy) · the TextInput · ✕ to clear
    component SearchBox: Rectangle {
        id: sb
        property bool busy: false
        property string icon: "search"
        property string placeholder
        property Item input: null
        default property alias field: sbRow.data
        Layout.fillWidth: true
        implicitHeight: 36
        radius: 18
        color: Qt.rgba(1, 1, 1, 0.05)
        border.width: 1
        border.color: sb.input && sb.input.activeFocus ? Qt.alpha(Theme.accent, 0.55) : "transparent"
        Label {
            visible: sb.input !== null && sb.input.text === ""
            x: 40
            anchors.verticalCenter: parent.verticalCenter
            text: sb.placeholder
            font.pixelSize: 13
            color: Theme.subtext
        }
        RowLayout {
            id: sbRow
            anchors { fill: parent; leftMargin: 14; rightMargin: 34 }
            spacing: 10
            Icon {
                text: sb.busy ? "progress_activity" : sb.icon
                size: 16
                color: sb.icon === "search" ? Theme.subtext : Theme.accent
                RotationAnimation on rotation { running: sb.busy; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
            }
        }
        BarButton {
            visible: sb.input !== null && sb.input.text !== ""
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            implicitWidth: 24
            implicitHeight: 24
            radius: 12
            onClicked: sb.input.text = ""
            Icon { text: "close"; size: 14; color: Theme.subtext }
        }
    }

    // One row of a list: cover (or number / icon) · title / subtitle · a count, or the row's own
    // buttons (shown on hover)
    component SongRow: Rectangle {
        id: rw
        property string thumb
        property bool thumbWide: false
        property string badge
        property string icon
        property color iconColor: Theme.subtext
        property string number
        property bool tile: false // the icon in a small rounded square, like a cover (easier to scan)
        property color tileColor: "transparent" // (transparent: the default grey)
        property string title
        property color titleColor: Theme.text
        property string subtitle
        property string trailing
        property bool highlighted: false
        // Drag to reorder: the list (a ListView with `property int dropTo`) and this row's place in it
        property bool draggable: false
        property var list: null
        property int rowIndex: -1
        signal reordered(int from, int to)
        // live: while dragging, ask the list to move this row (dragMove) as the mouse goes; dragDone
        // on release. (Otherwise one "reordered" at the end, with a line showing where it lands.)
        property bool live: false
        signal dragMove(int from, int to)
        signal dragStart(int from)
        signal dragDone()
        readonly property bool dropHere: list !== null && list.dropTo === rowIndex && dragging === false
        property bool dragging: false
        readonly property bool hovered: rwHover.hovered
        default property alias extras: rwExtras.data
        signal clicked
        height: thumbWide ? 54 : subtitle !== "" ? 46 : 38
        radius: 10
        color: highlighted ? Qt.alpha(Theme.accent, 0.12) : dragging ? Qt.rgba(0.2, 0.2, 0.28, 1) : hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
        z: dragging ? 10 : 0
        border.width: dragging ? 1 : 0
        border.color: Qt.alpha(Theme.accent, 0.5)
        HoverHandler { id: rwHover }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: rw.clicked()
        }
        Rectangle { // where a dragged row will land
            visible: rw.dropHere
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 6; rightMargin: 6 }
            height: 2
            radius: 1
            color: Theme.accent
        }
        RowLayout {
            anchors { fill: parent; leftMargin: rw.draggable ? 2 : 8; rightMargin: 6 }
            spacing: 10
            Item { // ⠿ handle
                visible: rw.draggable
                implicitWidth: 18
                implicitHeight: parent.height
                Icon { anchors.centerIn: parent; text: "drag_indicator"; size: 16; color: handleArea.containsMouse || rw.dragging ? Theme.text : Qt.rgba(1, 1, 1, rw.hovered ? 0.4 : 0.15) }
                MouseArea {
                    id: handleArea
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: true
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    function target(mouse) {
                        const p = mapToItem(rw.list.contentItem, mouse.x, mouse.y);
                        const i = rw.list.indexAt(10, p.y);
                        return i >= 0 ? i : p.y < 0 ? 0 : rw.list.count - 1;
                    }
                    onPressed: {
                        rw.dragging = true;
                        if (rw.live)
                            rw.dragStart(rw.rowIndex);
                    }
                    onPositionChanged: mouse => {
                        if (!pressed)
                            return;
                        // near the top / bottom edge: the list scrolls along
                        const vy = mapToItem(rw.list, mouse.x, mouse.y).y;
                        if (vy < 28)
                            rw.list.contentY = Math.max(rw.list.originY, rw.list.contentY - 14);
                        else if (vy > rw.list.height - 28)
                            rw.list.contentY = Math.min(rw.list.originY + rw.list.contentHeight - rw.list.height, rw.list.contentY + 14);
                        const t = target(mouse);
                        if (rw.live) {
                            if (t !== rw.rowIndex)
                                rw.dragMove(rw.rowIndex, t);
                        } else {
                            rw.list.dropTo = t;
                        }
                    }
                    onReleased: mouse => {
                        rw.dragging = false;
                        if (rw.live) {
                            rw.dragDone();
                            return;
                        }
                        const to = target(mouse);
                        rw.list.dropTo = -1;
                        if (to !== rw.rowIndex)
                            rw.reordered(rw.rowIndex, to);
                    }
                    onCanceled: {
                        rw.dragging = false;
                        if (rw.live)
                            rw.dragDone();
                        else
                            rw.list.dropTo = -1;
                    }
                }
                Tip { target: parent; show: handleArea.containsMouse && !rw.dragging; text: "Drag to reorder" }
            }
            Item {
                implicitWidth: rw.thumb !== "" ? (rw.thumbWide ? 72 : 34) : rw.tile ? 34 : 22
                implicitHeight: rw.thumb !== "" ? (rw.thumbWide ? 42 : 34) : rw.tile ? 34 : 22
                ClippingRectangle {
                    visible: rw.thumb !== ""
                    anchors.fill: parent
                    radius: 7
                    color: Qt.rgba(1, 1, 1, 0.06)
                    Image {
                        anchors.fill: parent
                        source: rw.thumb
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 160
                    }
                    Rectangle {
                        visible: rw.badge !== ""
                        anchors { right: parent.right; bottom: parent.bottom; margins: 3 }
                        implicitWidth: badgeLabel.implicitWidth + 6
                        implicitHeight: 14
                        radius: 4
                        color: "#cc000000"
                        Label { id: badgeLabel; anchors.centerIn: parent; text: rw.badge; font.pixelSize: 9; color: "white" }
                    }
                    Rectangle { // hover: ▶ over the cover
                        anchors.fill: parent
                        visible: rw.hovered && !rw.highlighted
                        color: "#66000000"
                        Icon { anchors.centerIn: parent; text: "play_arrow"; size: 20; color: "white" }
                    }
                    Rectangle { // playing: ≋ over the cover
                        anchors.fill: parent
                        visible: rw.highlighted
                        color: "#88000000"
                        Icon { anchors.centerIn: parent; text: "graphic_eq"; size: 18; fill: true; color: Theme.accent }
                    }
                }
                Label { anchors.centerIn: parent; visible: rw.thumb === "" && rw.number !== ""; text: rw.number; font.pixelSize: 11; color: Theme.subtext; font.features: { "tnum": 1 } }
                Rectangle {
                    anchors.fill: parent
                    visible: rw.tile && rw.thumb === "" && rw.number === ""
                    radius: 7
                    color: rw.highlighted ? Qt.alpha(Theme.accent, 0.22) : rw.tileColor.a > 0 ? rw.tileColor : Qt.rgba(1, 1, 1, 0.07)
                }
                Icon { anchors.centerIn: parent; visible: rw.thumb === "" && rw.number === "" && rw.icon !== ""; text: rw.icon; size: rw.tile ? 17 : 18; fill: rw.icon !== "play_arrow"; color: rw.iconColor }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: rw.title; font.pixelSize: 12; font.weight: rw.highlighted ? Font.DemiBold : Font.Medium; color: rw.titleColor }
                Label { visible: rw.subtitle !== ""; Layout.fillWidth: true; elide: Text.ElideRight; text: rw.subtitle; font.pixelSize: 10; color: Theme.subtext }
            }
            Label { visible: rw.trailing.trim() !== "" && !rw.hovered; text: rw.trailing; font.pixelSize: 11; color: Theme.subtext }
            Icon { visible: rw.trailing !== "" && rw.hovered && rwExtras.children.length === 0; text: "chevron_right"; size: 16; color: Theme.subtext }
            RowLayout { id: rwExtras; spacing: 2 }
        }
    }
}
