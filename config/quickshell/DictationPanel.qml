import QtQuick
import QtQuick.Layouts
import Quickshell

// Dictation: a big mic button (pulses while listening), language, speed / accuracy (downloads the
// speech model), type into the app or copy, and the latest transcripts
ColumnLayout {
    id: root

    property bool active: false
    readonly property bool listening: Dictation.phase === "listening"
    readonly property bool working: Dictation.phase === "transcribing"
    readonly property var current: Dictation.models.find(m => m.id === Dictation.model) || null

    Layout.fillWidth: true
    spacing: 10

    PanelHeader {
        icon: "mic"
        title: "Dictation"
    }

    // ---- The mic ----
    HeroCard {
        Layout.fillWidth: true
        implicitHeight: micRow.implicitHeight + 24

        RowLayout {
            id: micRow
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 14 }
            spacing: 14

            Item {
                implicitWidth: 60
                implicitHeight: 60

                Rectangle { // pulse while listening
                    anchors.centerIn: parent
                    width: 60
                    height: 60
                    radius: 30
                    color: Theme.red
                    opacity: 0
                    SequentialAnimation on scale {
                        running: root.listening
                        loops: Animation.Infinite
                        NumberAnimation { from: 1; to: 1.35; duration: 900; easing.type: Easing.OutCubic }
                    }
                    SequentialAnimation on opacity {
                        running: root.listening
                        loops: Animation.Infinite
                        NumberAnimation { from: 0.45; to: 0; duration: 900; easing.type: Easing.OutCubic }
                    }
                }
                BarButton {
                    anchors.fill: parent
                    radius: 30
                    enabled: Dictation.modelReady && !root.working
                    gradient: root.listening ? null : micGradient
                    color: root.listening ? Theme.red : Theme.accent
                    onClicked: {
                        ShellState.openPanel = "";
                        Dictation.toggle();
                    }
                    Icon {
                        text: root.listening ? "stop" : root.working ? "graphic_eq" : "mic"
                        fill: true
                        size: 28
                        color: root.listening ? "white" : Theme.accentText
                    }
                }
                Gradient {
                    id: micGradient
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Theme.accent }
                    GradientStop { position: 1; color: Theme.accent2 }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Label {
                    text: root.listening ? "Listening…" : root.working ? "Writing it down…" : !Dictation.modelReady ? "Get a speech model below" : "Ready to dictate"
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    color: root.listening ? Theme.red : Theme.text
                }
                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: root.listening ? "Click to stop and " + (Dictation.typeIntoApp ? "type it" : "copy it")
                        : "Super+Shift+D  ·  or right-click the mic in the bar"
                    font.pixelSize: 10
                    color: Theme.subtext
                }
            }
        }
    }

    // ---- Language ----
    SectionLabel { text: "Language" }
    Flow {
        Layout.fillWidth: true
        spacing: 5
        Repeater {
            model: Dictation.languages
            delegate: Chip {
                required property var modelData
                equal: false
                text: modelData.label
                selected: Dictation.language === modelData.code
                onClicked: {
                    Dictation.language = modelData.code;
                    Dictation.save();
                }
            }
        }
    }

    // ---- Speed · accuracy ----
    SectionLabel { text: "Speed  ·  accuracy" }
    RowLayout {
        Layout.fillWidth: true
        spacing: 5
        Repeater {
            model: Dictation.models
            delegate: Chip {
                required property var modelData
                readonly property bool installed: Dictation.installed.includes(modelData.id)
                icon: modelData.id === "base" ? "bolt" : modelData.id === "small" ? "balance" : "verified"
                text: modelData.label
                selected: Dictation.model === modelData.id
                onClicked: {
                    Dictation.model = modelData.id;
                    Dictation.save();
                    if (!installed && Dictation.downloading === "")
                        Dictation.download(modelData.id);
                }
            }
        }
    }
    // What the chosen one is, or its download
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: !root.current ? ""
                : Dictation.downloading === root.current.id ? "Downloading… " + Math.round(Dictation.downloadedMB) + " / " + root.current.size + " MB"
                : root.current.note + (Dictation.modelReady ? "" : "  ·  " + root.current.size + " MB download, click it again to get it")
            font.pixelSize: 10
            color: Theme.subtext
        }
        Rectangle {
            visible: root.current !== null && Dictation.downloading === root.current.id
            Layout.fillWidth: true
            implicitHeight: 5
            radius: 2.5
            color: Qt.rgba(1, 1, 1, 0.08)
            Rectangle {
                width: parent.width * Math.min(1, root.current ? Dictation.downloadedMB / root.current.size : 0)
                height: parent.height
                radius: 2.5
                color: Theme.accent
            }
        }
    }

    // ---- Output ----
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 48
        radius: Theme.cardRadius
        color: Theme.card
        border.color: Theme.cardBorder
        border.width: 1
        RowLayout {
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            spacing: 10
            Icon { text: Dictation.typeIntoApp ? "keyboard" : "content_paste"; size: 18; color: Theme.accent }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Label { text: Dictation.typeIntoApp ? "Type into the app" : "Copy to the clipboard"; font.pixelSize: 12 }
                Label { text: Dictation.typeIntoApp ? "Off: only copy the text" : "On: type it where the cursor is"; font.pixelSize: 10; color: Theme.subtext }
            }
            Toggle {
                checked: Dictation.typeIntoApp
                onToggled: {
                    Dictation.typeIntoApp = !Dictation.typeIntoApp;
                    Dictation.save();
                }
            }
        }
    }

    // ---- Recent ----
    SectionLabel { visible: Dictation.history.length > 0; text: "Recent" }
    Repeater {
        model: Dictation.history
        delegate: Rectangle {
            id: hist
            required property string modelData
            Layout.fillWidth: true
            implicitHeight: histText.contentHeight + 20
            radius: Theme.cardRadius
            color: histArea.containsMouse ? Theme.hover : Theme.card
            border.color: Theme.cardBorder
            border.width: 1

            MouseArea {
                id: histArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Quickshell.execDetached(["wl-copy", hist.modelData]) // click = copy
            }
            Text {
                id: histText
                anchors { left: parent.left; right: copyIcon.left; verticalCenter: parent.verticalCenter; leftMargin: 12; rightMargin: 8 }
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                text: hist.modelData
                font.family: Theme.font
                font.pixelSize: 12
                color: Theme.text
            }
            Icon {
                id: copyIcon
                anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 12 }
                text: "content_copy"
                size: 14
                color: histArea.containsMouse ? Theme.accent : Theme.subtext
            }
        }
    }
}
