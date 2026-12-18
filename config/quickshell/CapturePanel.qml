import QtQuick
import QtQuick.Layouts
import Quickshell

// Capture: Screenshot | Record. Screenshots: area / window / screen / all, a timer, annotate.
// Recording: area or screen, with no / mic / system / both sound. Latest captures below.
ColumnLayout {
    id: root

    property bool active: false
    property string tab: Capture.recording || Capture.saving ? "record" : "shot"

    Layout.fillWidth: true
    spacing: 10

    onActiveChanged: if (active) Capture.refreshRecent()

    PanelHeader {
        icon: "photo_camera"
        title: "Capture"

        // Colour picker, tucked away: click anywhere on screen → #hex in the clipboard (Super+Shift+C)
        BarButton {
            id: picker
            implicitWidth: 30
            implicitHeight: 30
            radius: 15
            color: "transparent"
            hoverColor: Qt.rgba(1, 1, 1, 0.1)
            onClicked: Capture.pickColor()
            Icon { text: "colorize"; size: 16; color: Theme.subtext }
            Rectangle { // last colour picked
                visible: Capture.lastColor !== ""
                x: parent.width - width - 4
                y: parent.height - height - 4
                width: 9
                height: 9
                radius: 4.5
                color: Capture.lastColor || "transparent"
                border.width: 1
                border.color: Qt.rgba(0, 0, 0, 0.5)
            }
        }
    }

    // ---- Screenshot | Record ----
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 36
        radius: 18
        color: Theme.card
        border.color: Theme.cardBorder
        border.width: 1

        Rectangle { // sliding highlight
            x: root.tab === "shot" ? 3 : parent.width / 2
            y: 3
            width: parent.width / 2 - 3
            height: parent.height - 6
            radius: height / 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Theme.accent }
                GradientStop { position: 1; color: Theme.accent2 }
            }
            Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }
        RowLayout {
            anchors.fill: parent
            spacing: 0
            Repeater {
                model: [{ id: "shot", icon: "screenshot_region", label: "Screenshot" }, { id: "record", icon: "videocam", label: "Record" }]
                delegate: MouseArea {
                    id: tabBtn
                    required property var modelData
                    readonly property bool on: root.tab === modelData.id
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.tab = modelData.id
                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6
                        Icon { text: tabBtn.modelData.icon; size: 16; fill: tabBtn.on; color: tabBtn.on ? Theme.accentText : Theme.subtext }
                        Label { text: tabBtn.modelData.label; font.pixelSize: 12; font.weight: Font.DemiBold; color: tabBtn.on ? Theme.accentText : Theme.text }
                    }
                }
            }
        }
    }

    // ================= Screenshot =================
    HeroCard {
        visible: root.tab === "shot"
        Layout.fillWidth: true
        implicitHeight: shotCol.implicitHeight + 24

        ColumnLayout {
            id: shotCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: [
                        { mode: "area", icon: "screenshot_region", label: "Area" },
                        { mode: "window", icon: "select_window", label: "Window" },
                        { mode: "screen", icon: "desktop_windows", label: "Screen" },
                        { mode: "all", icon: "view_column_2", label: "All" }
                    ]
                    delegate: Tile {
                        required property var modelData
                        icon: modelData.icon
                        label: modelData.label
                        onClicked: Capture.shot(modelData.mode)
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Icon { text: "timer"; size: 15; color: Theme.subtext }
                Repeater {
                    model: [0, 3, 5, 10]
                    delegate: Chip {
                        required property int modelData
                        text: modelData === 0 ? "Now" : modelData + " s"
                        selected: Capture.delay === modelData
                        onClicked: {
                            Capture.delay = modelData;
                            Capture.save();
                        }
                    }
                }
            }
        }
    }

    OptionRow {
        visible: root.tab === "shot"
        icon: "edit"
        title: "Annotate"
        subtitle: "Open the editor after taking it"
        checked: Capture.annotate
        onToggled: {
            Capture.annotate = !Capture.annotate;
            Capture.save();
        }
    }

    // ================= Record =================
    HeroCard {
        visible: root.tab === "record"
        dim: false
        Layout.fillWidth: true
        implicitHeight: recCol.implicitHeight + 24

        ColumnLayout {
            id: recCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 10

            Label { text: "WHAT"; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 1.2; color: Theme.subtext }
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: [{ mode: "area", icon: "screenshot_region", label: "An area" }, { mode: "screen", icon: "desktop_windows", label: "The screen" }]
                    delegate: Chip {
                        required property var modelData
                        icon: modelData.icon
                        text: modelData.label
                        enabled: !Capture.recording
                        selected: Capture.recMode === modelData.mode
                        onClicked: {
                            Capture.recMode = modelData.mode;
                            Capture.save();
                        }
                    }
                }
            }

            Label { text: "SOUND"; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 1.2; color: Theme.subtext }
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: [
                        { audio: "none", icon: "volume_off", label: "None" },
                        { audio: "mic", icon: "mic", label: "Mic" },
                        { audio: "system", icon: "volume_up", label: "System" },
                        { audio: "both", icon: "graphic_eq", label: "Both" }
                    ]
                    delegate: Chip {
                        required property var modelData
                        icon: modelData.icon
                        text: modelData.label
                        enabled: !Capture.recording
                        selected: Capture.recAudio === modelData.audio
                        onClicked: {
                            Capture.recAudio = modelData.audio;
                            Capture.save();
                        }
                    }
                }
            }

            // Start / stop (+ pause while recording)
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 6
            BarButton {
                visible: Capture.recording
                implicitWidth: 44
                implicitHeight: 44
                radius: 22
                color: Capture.paused ? Qt.alpha(Theme.yellow, 0.25) : Qt.rgba(1, 1, 1, 0.08)
                border.width: 1
                border.color: Capture.paused ? Qt.alpha(Theme.yellow, 0.6) : Theme.cardBorder
                onClicked: Capture.togglePause()
                Icon { text: Capture.paused ? "play_arrow" : "pause"; fill: true; size: 20; color: Capture.paused ? Theme.yellow : Theme.text }
            }
            BarButton {
                Layout.fillWidth: true
                implicitHeight: 44
                radius: 22
                color: Capture.recording || Capture.saving ? Qt.alpha(Theme.red, 0.22) : Theme.red
                border.width: 1
                border.color: Qt.alpha(Theme.red, 0.6)
                onClicked: Capture.toggleRecording()

                Rectangle {
                    implicitWidth: Capture.recording ? 12 : 14
                    implicitHeight: implicitWidth
                    radius: Capture.recording ? 3 : 7
                    color: Capture.recording ? Theme.red : "white"
                    SequentialAnimation on opacity {
                        running: Capture.recording
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.35; duration: 700 }
                        NumberAnimation { to: 1; duration: 700 }
                    }
                }
                Label {
                    text: Capture.saving ? "Saving…" : Capture.recording ? (Capture.paused ? "Paused  ·  " : "Stop  ·  ") + Math.floor(Capture.recSeconds / 60) + ":" + String(Capture.recSeconds % 60).padStart(2, "0") : "Start recording"
                    color: Capture.recording || Capture.saving ? Theme.red : "white"
                    font.pixelSize: 13
                    font.weight: Font.Bold
                }
            }
            }
        }
    }

    // ---- Recent ----
    SectionLabel { visible: Capture.recent.length > 0; text: "Recent" }
    RowLayout {
        visible: Capture.recent.length > 0
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: Capture.recent
            delegate: Rectangle {
                id: thumb
                required property string modelData
                readonly property bool isVideo: modelData.endsWith(".mp4")

                Layout.fillWidth: true
                Layout.preferredWidth: 10
                implicitHeight: 62
                radius: 12
                color: Theme.card
                clip: true

                Image {
                    anchors.fill: parent
                    visible: !thumb.isVideo
                    source: thumb.isVideo ? "" : "file://" + thumb.modelData
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 180
                }
                Icon { anchors.centerIn: parent; visible: thumb.isVideo; text: "movie"; size: 24; color: Theme.subtext }
                Rectangle { // frame
                    anchors.fill: parent
                    radius: parent.radius
                    color: thumbArea.containsMouse ? Qt.alpha(Theme.accent, 0.15) : "transparent"
                    border.color: thumbArea.containsMouse ? Theme.accent : Theme.cardBorder
                    border.width: 1
                }
                MouseArea {
                    id: thumbArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ShellState.openPanel = "";
                        const viewer = thumb.isVideo ? "mpv --force-window=yes" : "gwenview";
                        Settings.openFloating(viewer + " '" + thumb.modelData.replace(/'/g, "'\\\\''") + "'", "1100x720");
                    }
                }
            }
        }
    }

    // ---- Shortcuts as key caps ----
    Flow {
        Layout.fillWidth: true
        Layout.topMargin: 2
        spacing: 8
        Repeater {
            model: [["Print", "area"], ["Shift", "Print", "screen"], ["Ctrl", "Print", "window"], ["Super", "Print", "record"], ["Super", "Shift", "C", "color"]]
            delegate: RowLayout {
                id: keys
                required property var modelData
                spacing: 3
                Repeater {
                    model: keys.modelData.slice(0, -1)
                    delegate: Rectangle {
                        required property string modelData
                        implicitWidth: keyLabel.implicitWidth + 10
                        implicitHeight: 18
                        radius: 5
                        color: Qt.rgba(1, 1, 1, 0.08)
                        border.color: Theme.cardBorder
                        border.width: 1
                        Label { id: keyLabel; anchors.centerIn: parent; text: parent.modelData; font.pixelSize: 9; font.weight: Font.DemiBold }
                    }
                }
                Label { text: keys.modelData[keys.modelData.length - 1]; font.pixelSize: 10; color: Theme.subtext }
            }
        }
    }

    // A big screenshot choice
    component Tile: Rectangle {
        id: tile
        property string icon
        property string label
        signal clicked

        Layout.fillWidth: true
        Layout.preferredWidth: 10
        implicitHeight: 66
        radius: 14
        color: tileArea.containsMouse ? Qt.alpha(Theme.accent, 0.2) : Qt.rgba(1, 1, 1, 0.06)
        border.color: tileArea.containsMouse ? Qt.alpha(Theme.accent, 0.6) : Theme.cardBorder
        border.width: 1
        scale: tileArea.pressed ? 0.96 : 1
        Behavior on color { ColorAnimation { duration: 100 } }
        Behavior on scale { NumberAnimation { duration: 90 } }

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 5
            Icon { Layout.alignment: Qt.AlignHCenter; text: tile.icon; size: 24; color: tileArea.containsMouse ? Theme.accent : Theme.text }
            Label { Layout.alignment: Qt.AlignHCenter; text: tile.label; font.pixelSize: 11; font.weight: Font.DemiBold }
        }
        MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }

    // A setting with a switch, in a card
    component OptionRow: Rectangle {
        id: opt
        property string icon
        property string title
        property string subtitle
        property bool checked: false
        property bool action: false  // a button row (no switch)
        property string swatch: ""   // a colour shown on the right
        signal toggled
        Layout.fillWidth: true
        implicitHeight: 48
        radius: Theme.cardRadius
        color: opt.action && optArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Theme.card
        border.color: Theme.cardBorder
        border.width: 1
        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            spacing: 10
            Icon { text: opt.icon; size: 18; color: Theme.accent }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Label { text: opt.title; font.pixelSize: 12 }
                Label { text: opt.subtitle; font.pixelSize: 10; color: Theme.subtext }
            }
            Rectangle {
                visible: opt.swatch !== ""
                implicitWidth: 22
                implicitHeight: 22
                radius: 6
                color: opt.swatch || "transparent"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.2)
            }
            Icon { visible: opt.action; text: "chevron_right"; size: 18; color: Theme.subtext }
            Toggle { visible: !opt.action; checked: opt.checked; onToggled: opt.toggled() }
        }
        MouseArea {
            id: optArea
            visible: opt.action
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: opt.toggled()
        }
    }
}
