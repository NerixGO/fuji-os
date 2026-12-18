import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Services.Notifications

// One notification in the bell's list, as compact as it gets: app icon · title · time, and up to two
// lines of text. Hover: its actions and × show over the right end (nothing moves).
// Click = open it (the app's action + its window), right click = clear it.
Rectangle {
    id: row

    required property var notification
    property date time: new Date()
    property int count: 1 // identical ones merged into this row
    signal closed

    readonly property bool critical: notification.urgency === NotificationUrgency.Critical
    readonly property var buttons: notification.actions.filter(a => a.identifier !== "default" && a.text !== "")
    readonly property bool hovered: hover.hovered
    readonly property string title: notification.summary !== "" ? notification.summary : notification.appName
    readonly property string text: notification.body.replace(/<[^>]*>/g, "").replace(/\s+/g, " ").trim()

    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + 14
    radius: 10
    color: hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
    Behavior on color { ColorAnimation { duration: 100 } }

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
        onClicked: mouse => mouse.button === Qt.RightButton ? row.closed() : row.openApp()
    }

    Rectangle { // urgent: red edge
        visible: row.critical
        x: 0
        y: 6
        width: 3
        height: parent.height - 12
        radius: 1.5
        color: Theme.red
    }

    RowLayout {
        id: content
        x: 8
        y: 7
        width: parent.width - 16
        spacing: 10

        Rectangle {
            Layout.alignment: Qt.AlignTop
            implicitWidth: 30
            implicitHeight: 30
            radius: 9
            color: Qt.rgba(1, 1, 1, 0.06)
            IconImage {
                anchors.centerIn: parent
                implicitSize: 20
                source: Notifs.iconOfApp(row.notification)
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: row.title
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: row.critical ? Theme.red : Theme.text
                }
                Rectangle { // ×6
                    visible: row.count > 1
                    implicitWidth: countLabel.implicitWidth + 10
                    implicitHeight: 16
                    radius: 8
                    color: Qt.rgba(1, 1, 1, 0.1)
                    Label { id: countLabel; anchors.centerIn: parent; text: "×" + row.count; font.pixelSize: 10; font.weight: Font.Bold; color: Theme.subtext }
                }
                Label {
                    text: Notifs.now && Notifs.timeText(row.time)
                    font.pixelSize: 10
                    color: Theme.subtext
                    opacity: row.hovered ? 0 : 1
                }
            }
            Label {
                visible: row.text !== ""
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                text: row.text
                font.pixelSize: 11
                color: Theme.subtext
            }
            Label { // which app, when the title doesn't say
                visible: row.text === "" && row.notification.summary !== ""
                text: row.notification.appName
                font.pixelSize: 11
                color: Theme.subtext
            }
        }
    }

    // Hover: actions + × over the right end of the first line
    Rectangle {
        visible: row.hovered
        anchors { right: parent.right; top: parent.top; rightMargin: 6; topMargin: 5 }
        width: hoverRow.implicitWidth + 8
        height: 26
        radius: 13
        color: Qt.rgba(0.11, 0.11, 0.16, 0.98)
        border.width: 1
        border.color: Theme.cardBorder
        RowLayout {
            id: hoverRow
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: row.buttons.slice(0, 3)
                delegate: BarButton {
                    required property var modelData
                    implicitHeight: 20
                    implicitWidth: actLabel.implicitWidth + 16
                    radius: 10
                    onClicked: {
                        const n = row.notification; // invoke() can close it and destroy this row
                        modelData.invoke();
                        Notifs.dismiss(n);
                    }
                    Label { id: actLabel; text: modelData.text; font.pixelSize: 10; font.weight: Font.DemiBold; color: Theme.accent }
                }
            }
            BarButton {
                implicitWidth: 20
                implicitHeight: 20
                radius: 10
                onClicked: row.closed()
                Icon { text: "close"; size: 13; color: Theme.text }
            }
        }
    }
}
