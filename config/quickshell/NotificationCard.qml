import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Services.Notifications

// One notification. Three looks:
//   popup    the toast in the corner: app icon + name, title, text, actions, countdown line
//   grouped  a row inside its app's card in the bell's panel (no icon / app name: the card has them)
//   (none)   a standalone card
// Click = open it (the app's own action + its window to the front). Right click = hide the pop-up /
// clear it from the list. The × shows on hover.
Rectangle {
    id: card

    required property var notification
    property date time: new Date()
    property bool popup: false
    property bool grouped: false
    property real remaining: 1 // 0..1, pop-up countdown line

    signal closed

    readonly property bool critical: notification.urgency === NotificationUrgency.Critical
    readonly property var buttons: notification.actions.filter(a => a.identifier !== "default" && a.text !== "")
    readonly property var progress: notification.hints && notification.hints.value !== undefined ? notification.hints.value : -1
    readonly property bool hovered: hover.hovered
    property bool replying: false

    Layout.fillWidth: true
    implicitWidth: 380
    implicitHeight: body.implicitHeight + (grouped ? 18 : popup ? 26 : 22)
    radius: grouped ? 10 : 16
    color: grouped ? (hovered ? Qt.rgba(1, 1, 1, 0.04) : "transparent")
        : popup ? Qt.rgba(0.09, 0.09, 0.135, 0.97) : hovered ? Qt.rgba(1, 1, 1, 0.07) : Theme.card
    border.width: grouped ? 0 : 1
    border.color: critical ? Qt.alpha(Theme.red, 0.55) : popup ? Qt.alpha(Theme.accent, 0.25) : Theme.cardBorder
    clip: true
    Behavior on color { ColorAnimation { duration: 120 } }

    // The sending app's window: by desktop entry / app name against the window's app id, word by
    // word ("Telegram Desktop" → org.telegram.desktop)
    function appWindow() {
        const keys = [notification.desktopEntry, notification.appName].filter(k => k).map(k => k.toLowerCase());
        const words = keys.reduce((all, k) => all.concat(k.split(/[\s._-]+/)), []).filter(w => w.length > 2 && !["desktop", "org", "com", "app"].includes(w));
        return Hyprland.toplevels.values.find(t => {
            const id = t.wayland ? t.wayland.appId.toLowerCase() : "";
            return id && (keys.some(k => id.includes(k) || k.includes(id)) || words.some(w => id.includes(w)));
        }) || null;
    }
    function openApp() {
        const def = notification.actions.find(a => a.identifier === "default");
        const t = appWindow();
        if (def)
            def.invoke();
        if (t)
            ShellState.focusWindow(t.address);
        Notifs.dismiss(notification);
    }

    HoverHandler { id: hover }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                card.popup ? Notifs.hidePopup(card.notification) : card.closed();
            else
                card.openApp();
        }
    }

    Rectangle { // urgent: red edge
        visible: card.critical
        x: 0
        y: 8
        width: 3
        height: parent.height - 16
        radius: 1.5
        color: Theme.red
    }

    RowLayout {
        id: body
        x: card.grouped ? 10 : 13
        y: card.grouped ? 9 : card.popup ? 13 : 11
        width: parent.width - 2 * x
        spacing: 12

        // App icon (not in a group: the group shows it)
        Rectangle {
            visible: !card.grouped
            Layout.alignment: Qt.AlignTop
            implicitWidth: card.popup ? 40 : 34
            implicitHeight: implicitWidth
            radius: 11
            color: Qt.rgba(1, 1, 1, 0.06)
            IconImage {
                anchors.centerIn: parent
                implicitSize: parent.width - 12
                source: Notifs.iconOfApp(card.notification)
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            // App name (pop-ups / standalone) · time · ×
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Label {
                    visible: !card.grouped
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: (card.notification.appName || "Notification") + (card.critical ? "  ·  urgent" : "")
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: card.critical ? Theme.red : Theme.subtext
                }
                Label { // title (in a group it leads the line)
                    visible: card.grouped && card.notification.summary !== ""
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: card.notification.summary
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                Item {
                    visible: card.grouped && card.notification.summary === ""
                    Layout.fillWidth: true
                }
                Item { // time, or × on hover (same spot)
                    implicitWidth: Math.max(timeLabel.implicitWidth, 22)
                    implicitHeight: 20
                    Label {
                        id: timeLabel
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !card.hovered
                        text: Notifs.now && Notifs.timeText(card.time)
                        font.pixelSize: 10
                        color: Theme.subtext
                    }
                    BarButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: card.hovered
                        implicitWidth: 22
                        implicitHeight: 22
                        radius: 11
                        color: Qt.rgba(1, 1, 1, 0.08)
                        onClicked: card.closed()
                        Icon { text: "close"; size: 13; color: Theme.text }
                    }
                }
            }

            Label { // title (pop-ups / standalone)
                visible: !card.grouped && card.notification.summary !== ""
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                text: card.notification.summary
                font.pixelSize: card.popup ? 14 : 13
                font.weight: Font.DemiBold
            }

            Text { // body
                Layout.fillWidth: true
                visible: text !== ""
                wrapMode: Text.Wrap
                maximumLineCount: card.popup ? 4 : 3
                elide: Text.ElideRight
                text: card.notification.body
                textFormat: Text.StyledText
                font.family: Theme.font
                font.pixelSize: 12
                lineHeight: 1.1
                color: Theme.subtext
                linkColor: Theme.accent
                onLinkActivated: link => Qt.openUrlExternally(link)
            }

            // Progress (downloads, copies…)
            Rectangle {
                visible: card.progress >= 0
                Layout.fillWidth: true
                Layout.topMargin: 5
                implicitHeight: 5
                radius: 2.5
                color: Qt.rgba(1, 1, 1, 0.08)
                Rectangle {
                    width: parent.width * Math.min(1, card.progress / 100)
                    height: parent.height
                    radius: 2.5
                    color: Theme.accent
                }
            }

            // Inline reply (messengers)
            Rectangle {
                visible: card.replying
                Layout.fillWidth: true
                Layout.topMargin: 6
                implicitHeight: 34
                radius: 17
                color: Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                border.color: replyInput.activeFocus ? Qt.alpha(Theme.accent, 0.6) : Theme.cardBorder
                RowLayout {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 4 }
                    TextInput {
                        id: replyInput
                        Layout.fillWidth: true
                        font.family: Theme.font
                        font.pixelSize: 12
                        color: Theme.text
                        clip: true
                        onAccepted: card.sendReply()
                        Keys.onEscapePressed: card.replying = false
                        Label {
                            visible: replyInput.text === ""
                            text: card.notification.inlineReplyPlaceholder || "Reply…"
                            color: Theme.subtext
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    BarButton {
                        implicitWidth: 28
                        implicitHeight: 28
                        radius: 14
                        color: Theme.accent
                        hoverColor: Qt.lighter(Theme.accent, 1.12)
                        onClicked: card.sendReply()
                        Icon { text: "send"; size: 14; fill: true; color: Theme.accentText }
                    }
                }
            }

            // Actions: small pills
            Flow {
                visible: card.buttons.length > 0 || (card.notification.hasInlineReply && !card.replying)
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 6
                ActionPill {
                    visible: card.notification.hasInlineReply && !card.replying
                    icon: "reply"
                    text: "Reply"
                    accent: true
                    onClicked: {
                        card.replying = true;
                        replyInput.forceActiveFocus();
                    }
                }
                Repeater {
                    model: card.buttons
                    delegate: ActionPill {
                        required property var modelData
                        text: modelData.text
                        onClicked: {
                            const n = card.notification; // invoke() can close it and destroy this card
                            modelData.invoke();
                            Notifs.dismiss(n);
                        }
                    }
                }
            }
        }
    }

    function sendReply() {
        if (replyInput.text.trim() === "")
            return;
        notification.sendInlineReply(replyInput.text);
        Notifs.dismiss(notification);
    }

    // Pop-up countdown
    Rectangle {
        visible: card.popup && !card.critical
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 14
        anchors.bottomMargin: 5
        width: (parent.width - 28) * card.remaining
        height: 2
        radius: 1
        color: Qt.alpha(Theme.accent, 0.6)
    }

    component ActionPill: BarButton {
        id: ap
        property string icon: ""
        property string text
        property bool accent: false
        implicitHeight: 28
        implicitWidth: apRow.implicitWidth + 24
        radius: 14
        color: accent ? Qt.alpha(Theme.accent, 0.16) : Qt.rgba(1, 1, 1, 0.07)
        hoverColor: accent ? Qt.alpha(Theme.accent, 0.28) : Qt.rgba(1, 1, 1, 0.14)
        RowLayout {
            id: apRow
            spacing: 5
            Icon { visible: ap.icon !== ""; text: ap.icon; size: 14; color: ap.accent ? Theme.accent : Theme.text }
            Label { text: ap.text; font.pixelSize: 11; font.weight: Font.DemiBold; color: ap.accent ? Theme.accent : Theme.text }
        }
    }
}
