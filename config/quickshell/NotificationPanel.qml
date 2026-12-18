import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import Quickshell.Widgets

// The bell's panel, built for room: a slim header, app filters, then one dense list (newest first).
// Opening it marks everything as read.
ColumnLayout {
    id: root

    property bool active: false
    property string app: "" // filter: "" = all apps

    readonly property var filtered: app === "" ? Notifs.items : Notifs.items.filter(it => (it.n.appName || "Other") === app)
    // Identical ones (same app, title and text) become one row with a count: [{ n, time, all: [n…] }]
    readonly property var shown: {
        const out = [], at = {};
        for (const it of filtered) {
            const key = it.n.appName + "\u0001" + it.n.summary + "\u0001" + it.n.body;
            if (at[key] !== undefined) {
                out[at[key]].all.push(it.n);
            } else {
                at[key] = out.length;
                out.push({ n: it.n, time: it.time, all: [it.n] });
            }
        }
        return out;
    }

    Layout.fillWidth: true
    spacing: 10

    onActiveChanged: {
        if (active) {
            Notifs.markRead();
            app = "";
        }
        clearButton.asking = false;
    }
    // the filtered app has nothing left: back to all
    onFilteredChanged: if (app !== "" && filtered.length === 0) app = ""

    // ================= Header =================
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Label { text: "Notifications"; font.pixelSize: 16; font.weight: Font.Bold }
        Rectangle {
            visible: Notifs.items.length > 0
            implicitWidth: countLabel.implicitWidth + 14
            implicitHeight: 20
            radius: 10
            color: Qt.alpha(Theme.accent, 0.18)
            Label { id: countLabel; anchors.centerIn: parent; text: Notifs.items.length; font.pixelSize: 11; font.weight: Font.Bold; color: Theme.accent }
        }
        Item { Layout.fillWidth: true }
        // Silent (do not disturb): a real switch, so on / off is obvious
        Rectangle {
            implicitWidth: silentRow.implicitWidth + 20
            implicitHeight: 30
            radius: 15
            color: Notifs.dnd ? Qt.alpha(Theme.accent, 0.14) : silentArea.containsMouse ? Theme.hover : Qt.rgba(1, 1, 1, 0.05)
            border.width: 1
            border.color: Notifs.dnd ? Qt.alpha(Theme.accent, 0.45) : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
            MouseArea { id: silentArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Notifs.setDnd(!Notifs.dnd) }
            RowLayout {
                id: silentRow
                anchors.centerIn: parent
                spacing: 7
                Icon { text: "bedtime"; size: 15; fill: Notifs.dnd; color: Notifs.dnd ? Theme.accent : Theme.subtext }
                Label { text: "Silent"; font.pixelSize: 11; font.weight: Font.DemiBold; color: Notifs.dnd ? Theme.accent : Theme.subtext }
                Toggle { scale: 0.8; checked: Notifs.dnd; onToggled: Notifs.setDnd(!Notifs.dnd) }
            }
        }

        // Clear: a small icon, set apart; the first click asks, the second clears
        BarButton {
            id: clearButton
            property bool asking: false
            visible: Notifs.items.length > 0
            Layout.leftMargin: 6
            implicitHeight: 30
            implicitWidth: asking ? clearRow.implicitWidth + 22 : 30
            radius: 15
            color: asking ? Qt.alpha(Theme.red, 0.22) : "transparent"
            hoverColor: asking ? Qt.alpha(Theme.red, 0.32) : Theme.hover
            Behavior on implicitWidth { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            onClicked: {
                if (!asking) {
                    asking = true;
                    clearTimeout.restart();
                    return;
                }
                asking = false;
                root.app === "" ? Notifs.clearAll() : Notifs.clearApp(root.app);
            }
            Timer { id: clearTimeout; interval: 3000; onTriggered: clearButton.asking = false }
            RowLayout {
                id: clearRow
                spacing: 5
                Icon { text: "delete_sweep"; size: 17; color: clearButton.asking ? Theme.red : Theme.subtext }
                Label {
                    visible: clearButton.asking
                    text: "Clear " + (root.app === "" ? Notifs.items.length : root.filtered.length) + "?"
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: Theme.red
                }
            }
        }
    }

    // ================= Filter by app =================
    Flickable { // one row of chips, scrolls sideways if there are many apps
        visible: Notifs.groups.length > 1
        Layout.fillWidth: true
        implicitHeight: 28
        contentWidth: chips.implicitWidth
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.HorizontalFlick
        Row {
            id: chips
            spacing: 6
            FilterChip { text: "All"; count: Notifs.items.length; chosen: root.app === ""; onClicked: root.app = "" }
            Repeater {
                model: Notifs.groups
                delegate: FilterChip {
                    required property var modelData
                    text: modelData.app
                    count: modelData.items.length
                    iconSource: Notifs.iconOfApp(modelData.items[0].n)
                    chosen: root.app === modelData.app
                    onClicked: root.app = root.app === modelData.app ? "" : modelData.app
                }
            }
        }
    }

    // ================= The list =================
    Flickable {
        id: list
        visible: root.shown.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(rows.implicitHeight, 620)
        contentHeight: rows.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: rows.implicitHeight > list.height ? QQC.ScrollBar.AsNeeded : QQC.ScrollBar.AlwaysOff }

        ColumnLayout {
            id: rows
            width: list.width - (implicitHeight > list.height ? 10 : 0)
            spacing: 1
            Repeater {
                model: root.shown
                delegate: NotificationRow {
                    required property var modelData
                    notification: modelData.n
                    time: modelData.time
                    count: modelData.all.length
                    onClosed: {
                        for (const n of modelData.all.slice())
                            Notifs.dismiss(n);
                    }
                }
            }
        }
    }

    // ================= Nothing here =================
    RowLayout {
        visible: Notifs.items.length === 0
        Layout.fillWidth: true
        Layout.topMargin: 6
        Layout.bottomMargin: 8
        spacing: 12
        Rectangle {
            implicitWidth: 44
            implicitHeight: 44
            radius: 22
            color: Qt.alpha(Theme.accent, 0.12)
            Icon { anchors.centerIn: parent; text: "done_all"; size: 22; color: Theme.accent }
        }
        ColumnLayout {
            spacing: 1
            Label { text: "You're all caught up"; font.pixelSize: 14; font.weight: Font.Bold }
            Label { text: Notifs.dnd ? "Silent mode is on" : "New notifications land here"; font.pixelSize: 11; color: Theme.subtext }
        }
    }

    component HeaderButton: BarButton {
        id: hb
        property string icon
        property string label: ""
        property bool on: false
        implicitHeight: 30
        implicitWidth: label === "" ? 30 : hbRow.implicitWidth + 20
        radius: 15
        color: on ? Qt.alpha(Theme.accent, 0.2) : Qt.rgba(1, 1, 1, 0.06)
        hoverColor: on ? Qt.alpha(Theme.accent, 0.3) : Qt.rgba(1, 1, 1, 0.12)
        RowLayout {
            id: hbRow
            spacing: 5
            Icon { text: hb.icon; size: 16; fill: hb.on; color: hb.on ? Theme.accent : Theme.text }
            Label { visible: hb.label !== ""; text: hb.label; font.pixelSize: 11; font.weight: Font.DemiBold; color: hb.on ? Theme.accent : Theme.text }
        }
    }

    component FilterChip: Rectangle {
        id: fc
        property string text
        property int count: 0
        property string iconSource: ""
        property bool chosen: false
        signal clicked
        width: fcRow.implicitWidth + 18
        height: 28
        radius: 14
        color: chosen ? Qt.alpha(Theme.accent, 0.18) : fcArea.containsMouse ? Theme.hover : Qt.rgba(1, 1, 1, 0.05)
        border.width: 1
        border.color: chosen ? Qt.alpha(Theme.accent, 0.6) : "transparent"
        MouseArea { id: fcArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: fc.clicked() }
        RowLayout {
            id: fcRow
            anchors.centerIn: parent
            spacing: 5
            IconImage { visible: fc.iconSource !== ""; implicitSize: 15; source: fc.iconSource }
            Label { Layout.maximumWidth: 110; elide: Text.ElideRight; text: fc.text; font.pixelSize: 11; font.weight: fc.chosen ? Font.Bold : Font.DemiBold; color: fc.chosen ? Theme.accent : Theme.text }
            Label { text: fc.count; font.pixelSize: 10; color: Theme.subtext }
        }
    }
}
