import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Chat window: a normal desktop window (tiles like other apps) with the same conversation as
// Spotlight. Enter sends, Shift+Enter for a new line.
FloatingWindow {
    id: window

    title: "Chat · " + Agent.selected.label
    visible: false
    implicitWidth: 560
    implicitHeight: 720
    color: Theme.surface

    // Spotlight's conversation plus the one being written
    readonly property var messages: Agent.question !== "" ? Agent.history.concat([{ q: Agent.question, a: Agent.answer, live: true }]) : Agent.history

    Connections {
        target: ShellState
        function onChatRequested() {
            // Already open: bring it to the front. Otherwise (never opened, or closed with Super+W,
            // which doesn't reset `visible`) map it again.
            const t = window.visible ? Hyprland.toplevels.values.find(t => t.title === window.title) : null;
            if (t) {
                ShellState.focusWindow(t.address);
            } else {
                window.visible = false;
                window.visible = true;
            }
            input.forceActiveFocus();
        }
    }

    IpcHandler {
        target: "chat"
        function open(): void {
            ShellState.openChat();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        // ---- Header: agent + new chat ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                implicitWidth: 30
                implicitHeight: 30
                radius: 9
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Agent.selected.kind === "claude" ? Theme.accent : Theme.accent }
                    GradientStop { position: 1; color: Agent.selected.kind === "claude" ? "#c96442" : Theme.accent2 }
                }
                Icon { anchors.centerIn: parent; text: Agent.selected.kind === "claude" ? "auto_awesome" : "memory"; fill: true; size: 18; color: "white" }
            }

            // Agent switcher
            Flow {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: Agent.agents
                    delegate: BarButton {
                        id: agentChip
                        required property var modelData
                        readonly property bool chosen: Agent.selectedId === modelData.id
                        implicitHeight: 26
                        active: chosen
                        color: chosen ? Qt.alpha(Theme.accent, 0.18) : Qt.alpha(Theme.text, 0.05)
                        onClicked: Agent.select(modelData.id)
                        Label {
                            text: agentChip.modelData.label.replace("Claude ", "")
                            font.pixelSize: 11
                            color: agentChip.chosen ? Theme.accent : Theme.text
                        }
                    }
                }
            }

            BarButton {
                implicitHeight: 28
                onClicked: {
                    Agent.reset();
                    input.forceActiveFocus();
                }
                Icon { text: "edit_square"; size: 16; color: Theme.subtext }
                Label { text: "New chat"; font.pixelSize: 11; color: Theme.subtext }
            }
        }

        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }

        // ---- Messages ----
        ListView {
            id: list

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 14
            model: window.messages
            boundsBehavior: Flickable.StopAtBounds
            // Stay at the bottom while an answer streams in
            onContentHeightChanged: if (Agent.busy) positionViewAtEnd()
            onCountChanged: positionViewAtEnd()

            delegate: ColumnLayout {
                id: msg

                required property var modelData
                required property int index

                width: list.width
                spacing: 8

                // You
                Rectangle {
                    Layout.alignment: Qt.AlignRight
                    Layout.maximumWidth: list.width * 0.8
                    implicitWidth: qText.implicitWidth + 24
                    implicitHeight: qText.implicitHeight + 16
                    radius: 14
                    color: Qt.alpha(Theme.accent, 0.16)
                    border.color: Qt.alpha(Theme.accent, 0.3)
                    border.width: 1

                    TextEdit {
                        id: qText
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, list.width * 0.8 - 24)
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        text: msg.modelData.q
                        color: Theme.text
                        selectionColor: Qt.alpha(Theme.accent, 0.4)
                        font.family: Theme.font
                        font.pixelSize: 13
                    }
                }

                // Agent
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Icon {
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: 2
                        text: "auto_awesome"
                        fill: true
                        size: 16
                        color: Theme.accent
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        TextEdit {
                            Layout.fillWidth: true
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.Wrap
                            textFormat: TextEdit.MarkdownText
                            text: msg.modelData.a !== "" ? msg.modelData.a : (Agent.status || "Thinking…")
                            color: msg.modelData.a !== "" ? Theme.text : Theme.subtext
                            selectionColor: Qt.alpha(Theme.accent, 0.4)
                            font.family: Theme.font
                            font.pixelSize: 13
                            onLinkActivated: link => Qt.openUrlExternally(link)
                        }

                        BarButton {
                            visible: msg.modelData.a !== "" && !(msg.modelData.live && Agent.busy)
                            implicitHeight: 22
                            onClicked: Quickshell.execDetached(["wl-copy", msg.modelData.a])
                            Icon { text: "content_copy"; size: 13; color: Theme.subtext }
                            Label { text: "Copy"; font.pixelSize: 10; color: Theme.subtext }
                        }
                    }
                }
            }

            // Empty state
            ColumnLayout {
                anchors.centerIn: parent
                visible: list.count === 0
                spacing: 8

                Icon { Layout.alignment: Qt.AlignHCenter; text: "auto_awesome"; fill: true; size: 44; color: Theme.accent }
                Label { Layout.alignment: Qt.AlignHCenter; text: "Ask " + Agent.selected.label + " anything"; font.pixelSize: 16; font.weight: Font.DemiBold }
                Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: Agent.selected.kind === "claude" ? "It can search the web for current info" : "Runs on your computer: private and offline"
                    color: Theme.subtext
                }
            }
        }

        // ---- Input ----
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Math.min(160, Math.max(46, input.contentHeight + 22))
            radius: 14
            color: Theme.surface2
            border.color: input.activeFocus ? Qt.alpha(Theme.accent, 0.6) : Theme.border
            border.width: 1

            Flickable {
                id: inputFlick
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 50
                anchors.topMargin: 11
                anchors.bottomMargin: 11
                contentHeight: input.contentHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                TextEdit {
                    id: input
                    width: inputFlick.width
                    wrapMode: TextEdit.Wrap
                    font.family: Theme.font
                    font.pixelSize: 13
                    color: Theme.text
                    selectionColor: Qt.alpha(Theme.accent, 0.4)
                    focus: true

                    function send() {
                        const q = text.trim();
                        if (q === "" || Agent.busy)
                            return;
                        text = "";
                        Agent.ask(q);
                    }

                    Keys.onPressed: event => {
                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                            send();
                            event.accepted = true;
                        }
                    }

                    Label {
                        visible: input.text === ""
                        text: Agent.history.length > 0 || Agent.question !== "" ? "Reply…" : "Message " + Agent.selected.label + "…"
                        color: Theme.subtext
                        font.pixelSize: 13
                    }
                }
            }

            BarButton {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 8
                implicitWidth: 32
                implicitHeight: 30
                radius: 10
                color: Agent.busy ? Qt.alpha(Theme.red, 0.8) : input.text.trim() !== "" ? Theme.accent : Qt.alpha(Theme.text, 0.08)
                onClicked: Agent.busy ? Agent.stop() : input.send()
                Icon {
                    text: Agent.busy ? "stop" : "arrow_upward"
                    fill: true
                    size: 18
                    color: Agent.busy ? "white" : input.text.trim() !== "" ? Theme.accentText : Theme.subtext
                }
            }
        }
    }
}
