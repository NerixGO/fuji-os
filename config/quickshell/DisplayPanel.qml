import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

// The bar's Display panel, laid out like a control center: each screen with a big brightness slider
// (and its refresh rate / size in small menus), then toggle tiles (night light, other screens).
ColumnLayout {
    id: root

    property bool active: false
    readonly property color night: "#ffb347"
    readonly property var screensOn: Displays.monitors.filter(m => !m.disabled)

    function nameOf(m) {
        return Displays.isLaptop(m) ? "Laptop screen" : (m.model || m.description || m.name).replace(/\s+0x\w+$/, "");
    }

    Layout.fillWidth: true
    spacing: 14

    onActiveChanged: if (active) Displays.refresh()

    // ================= Header =================
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Rectangle {
            implicitWidth: 36
            implicitHeight: 36
            radius: 12
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.4) }
                GradientStop { position: 1; color: Qt.alpha(Theme.accent2, 0.15) }
            }
            Icon { anchors.centerIn: parent; text: Displays.nightMode ? "nightlight" : "brightness_medium"; size: 19; fill: true; color: Theme.text }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label { Layout.fillWidth: true; text: "Display"; font.pixelSize: 16; font.weight: Font.Bold }
            Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: (root.screensOn.length === 1 ? "1 screen" : root.screensOn.length + " screens") + "  ·  night light " + (Displays.nightMode ? "on" : "off")
                font.pixelSize: 11
                color: Theme.subtext
            }
        }
        BarButton { // Fuji Settings → Displays
            implicitWidth: 30
            implicitHeight: 30
            radius: 15
            color: Qt.rgba(1, 1, 1, 0.06)
            hoverColor: Qt.rgba(1, 1, 1, 0.12)
            onClicked: {
                ShellState.openPanel = "";
                Quickshell.execDetached(["qs", "ipc", "call", "settings", "open", "display"]);
            }
            Icon { text: "settings"; size: 16; color: Theme.subtext }
        }
    }

    // ================= Each screen that's on =================
    Repeater {
        model: root.screensOn
        delegate: Rectangle {
          id: scrCard
          required property var modelData
          Layout.fillWidth: true
          implicitHeight: scr.implicitHeight + 14
          color: "transparent"
          Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Theme.border }
          ColumnLayout {
            id: scr
            readonly property var modelData: scrCard.modelData
            readonly property var level: Displays.brightness[modelData.name]
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 14 }
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Icon { text: Displays.isLaptop(scr.modelData) ? "laptop" : "desktop_windows"; size: 16; color: Theme.subtext }
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: root.nameOf(scr.modelData); font.pixelSize: 12; font.weight: Font.DemiBold }
                MiniMenu { // refresh rate
                    visible: Displays.rates(scr.modelData).length > 1
                    text: Math.round(scr.modelData.refreshRate) + " Hz"
                    options: Displays.rates(scr.modelData).slice().reverse().map(r => ({ value: r.mode, label: r.hz + " Hz", chosen: Math.round(scr.modelData.refreshRate) === r.hz }))
                    onPicked: v => Displays.setRate(scr.modelData, v)
                }
                MiniMenu { // size of text and apps
                    text: Math.round(scr.modelData.scale * 100) + "%"
                    options: Displays.scales.map(s => ({ value: s, label: Math.round(s * 100) + "%" + (s === 1 ? " · more space" : s >= 2 ? " · larger text" : ""), chosen: Math.abs(scr.modelData.scale - s) < 0.01 }))
                    onPicked: v => Displays.setScale(scr.modelData, v)
                }
                BarButton { // turn this screen off (not the last one on)
                    visible: Displays.enabledCount > 1
                    implicitWidth: 24
                    implicitHeight: 24
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.06)
                    hoverColor: Qt.alpha(Theme.red, 0.25)
                    onClicked: Displays.setEnabled(scr.modelData, false)
                    Icon { text: "power_settings_new"; size: 14; color: Theme.subtext }
                }
            }

            PillSlider {
                visible: scr.level !== undefined
                icon: scr.level !== undefined && scr.level < 0.4 ? "brightness_low" : "brightness_high"
                value: scr.level !== undefined ? scr.level : 0
                onMoved: v => Displays.setBrightness(scr.modelData.name, Math.max(0.05, v))
            }
            Rectangle {
                visible: scr.level === undefined
                Layout.fillWidth: true
                implicitHeight: 40
                radius: 20
                color: Qt.rgba(1, 1, 1, 0.05)
                RowLayout {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                    spacing: 8
                    Icon { text: "brightness_6"; size: 16; color: Theme.subtext }
                    Label { Layout.fillWidth: true; elide: Text.ElideRight; text: "Brightness: on the monitor's own buttons"; font.pixelSize: 11; color: Theme.subtext }
                }
            }
          }
        }
    }

    // ================= Screens that are off =================
    Repeater {
        model: Displays.monitors.filter(m => m.disabled)
        delegate: Rectangle {
            id: offRow
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: 36
            color: "transparent"
            RowLayout {
                anchors { fill: parent; leftMargin: 0; rightMargin: 0 }
                spacing: 8
                Icon { text: Displays.isLaptop(offRow.modelData) ? "laptop" : "desktop_windows"; size: 16; color: Theme.subtext }
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: root.nameOf(offRow.modelData) + "  ·  off"; font.pixelSize: 12; color: Theme.subtext }
                BarButton {
                    implicitHeight: 26
                    implicitWidth: onRow.implicitWidth + 18
                    radius: 13
                    color: "transparent"
                    hoverColor: Qt.rgba(1, 1, 1, 0.1)
                    onClicked: Displays.setEnabled(offRow.modelData, true)
                    RowLayout {
                        id: onRow
                        spacing: 4
                        Icon { text: "power_settings_new"; size: 14; color: Theme.accent }
                        Label { text: "Turn on"; font.pixelSize: 11; color: Theme.accent }
                    }
                }
            }
        }
    }

    // ================= Night light =================
    Rectangle {
        visible: Displays.nightAvailable
        Layout.fillWidth: true
        implicitHeight: 52
        color: "transparent"
        Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Theme.border }
        MouseArea { id: nightArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Displays.nightMode = !Displays.nightMode }
        RowLayout {
            anchors { fill: parent; topMargin: 8; leftMargin: 0; rightMargin: 0 }
            spacing: 10
            Rectangle {
                implicitWidth: 36
                implicitHeight: 36
                radius: 18
                color: Displays.nightMode ? root.night : Qt.rgba(1, 1, 1, 0.1)
                Behavior on color { ColorAnimation { duration: 150 } }
                Icon { anchors.centerIn: parent; text: "nightlight"; size: 18; fill: Displays.nightMode; color: Displays.nightMode ? "#1c1c26" : Theme.text }
            }
            Label { text: "Night light"; font.pixelSize: 13; font.weight: Font.DemiBold }
            Label {
                Layout.fillWidth: true
                text: Displays.nightMode ? "·  " + Displays.temperature + " K" : ""
                font.pixelSize: 12
                color: Theme.subtext
            }
            Toggle { checked: Displays.nightMode; onToggled: Displays.nightMode = !Displays.nightMode }
        }
    }
    ColumnLayout { // warmth
        visible: Displays.nightAvailable && Displays.nightMode
        Layout.fillWidth: true
        Layout.leftMargin: 46
        spacing: 10
        WarmthSlider { Layout.fillWidth: true }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [{ k: 2700, label: "Candle" }, { k: 3500, label: "Warm" }, { k: 4500, label: "Soft" }]
                delegate: Rectangle {
                    id: pre
                    required property var modelData
                    readonly property bool chosen: Math.abs(Displays.temperature - modelData.k) < 100
                    Layout.fillWidth: true
                    implicitHeight: 26
                    radius: 13
                    color: chosen ? Qt.alpha(root.night, 0.2) : preArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.04)
                    MouseArea { id: preArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Displays.temperature = pre.modelData.k }
                    Label { anchors.centerIn: parent; text: pre.modelData.label; font.pixelSize: 11; font.weight: pre.chosen ? Font.DemiBold : Font.Normal; color: pre.chosen ? root.night : Theme.text }
                }
            }
        }
    }

    // ================= Pieces =================

    // Night light warmth: a slim track in the actual colors (candle → cool), a knob in the current one
    component WarmthSlider: Item {
        id: ws
        readonly property real value: (Displays.temperature - 2500) / 4000 // 0 = warmest
        function kelvinOf(t) {
            return Math.round((2500 + Math.max(0, Math.min(1, t)) * 4000) / 100) * 100;
        }
        function colorAt(t) { // rough color of light at that warmth
            const a = Qt.color("#ff8a3d"), b = Qt.color("#ffd9a8"), c = Qt.color("#f4f1ec");
            return t < 0.5 ? Qt.rgba(a.r + (b.r - a.r) * t * 2, a.g + (b.g - a.g) * t * 2, a.b + (b.b - a.b) * t * 2, 1)
                : Qt.rgba(b.r + (c.r - b.r) * (t - 0.5) * 2, b.g + (c.g - b.g) * (t - 0.5) * 2, b.b + (c.b - b.b) * (t - 0.5) * 2, 1);
        }
        implicitHeight: 34
        Label { anchors { left: parent.left; top: parent.top } text: "Warmer"; font.pixelSize: 10; color: Theme.subtext }
        Label { anchors { horizontalCenter: knob.horizontalCenter; top: parent.top } text: Displays.temperature + " K"; font.pixelSize: 10; font.weight: Font.DemiBold; color: ws.colorAt(ws.value) }
        Label { anchors { right: parent.right; top: parent.top } text: "Cooler"; font.pixelSize: 10; color: Theme.subtext }
        Rectangle { // track
            id: track
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 5 }
            height: 6
            radius: 3
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#ff8a3d" }
                GradientStop { position: 0.5; color: "#ffd9a8" }
                GradientStop { position: 1; color: "#f4f1ec" }
            }
            opacity: 0.85
        }
        Rectangle {
            id: knob
            width: 16
            height: 16
            radius: 8
            x: ws.value * (ws.width - width)
            anchors.verticalCenter: track.verticalCenter
            color: ws.colorAt(ws.value)
            border.width: 3
            border.color: "#1c1c26"
            Behavior on x { enabled: !wsArea.pressed; NumberAnimation { duration: 120 } }
        }
        MouseArea {
            id: wsArea
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => Displays.temperature = ws.kelvinOf((mouse.x - 8) / (ws.width - 16))
            onPositionChanged: mouse => { if (pressed) Displays.temperature = ws.kelvinOf((mouse.x - 8) / (ws.width - 16)); }
            onWheel: wheel => {
                Displays.temperature = Math.max(2500, Math.min(6500, Displays.temperature + (wheel.angleDelta.y > 0 ? 100 : -100)));
                wheel.accepted = true;
            }
        }
    }

    // Thick pill slider: icon inside on the left, the value on the right; drag, click or scroll
    component PillSlider: ClippingRectangle { // clips the fill to the pill's rounded shape
        id: ps
        property real value: 0
        property string icon: "brightness_high"
        property color tint: Theme.text
        readonly property bool themed: tint === Theme.text // no own tint: the theme's accent colors
        property bool showPercent: true
        property string label: ""
        signal moved(real v)
        function setFrom(x) {
            ps.moved(Math.max(0, Math.min(1, x / width)));
        }
        Layout.fillWidth: true
        implicitHeight: 40
        radius: 20
        color: Qt.rgba(1, 1, 1, 0.07)
        clip: true
        Rectangle { // filled part: grows from nothing (nothing shows at the lowest level)
            width: parent.width * Math.max(0, Math.min(1, ps.value))
            height: parent.height
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: ps.themed ? Qt.alpha(Theme.accent, 0.55) : Qt.alpha(ps.tint, 0.45) }
                GradientStop { position: 1; color: ps.themed ? Qt.alpha(Theme.accent2, 0.75) : Qt.alpha(ps.tint, 0.7) }
            }
            Behavior on width { enabled: !psArea.pressed; NumberAnimation { duration: 120 } }
        }
        Icon {
            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
            text: ps.icon
            size: 18
            fill: true
            color: Theme.text
        }
        Label {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            text: ps.showPercent ? Math.round(ps.value * 100) + "%" : ps.label
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: Theme.text
        }
        MouseArea {
            id: psArea
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => ps.setFrom(mouse.x)
            onPositionChanged: mouse => { if (pressed) ps.setFrom(mouse.x); }
            // scroll: 5% per step, landing on whole 5% steps
            onWheel: wheel => {
                const step = wheel.angleDelta.y > 0 ? 1 : wheel.angleDelta.y < 0 ? -1 : 0;
                if (step === 0)
                    return;
                const now = Math.round(ps.value * 20);
                ps.moved(Math.max(0, Math.min(20, now + step)) / 20);
                wheel.accepted = true;
            }
        }
    }

    // Small "144 Hz ⌄" menu
    component MiniMenu: Rectangle {
        id: mm
        property string text
        property var options: [] // [{ value, label, chosen }]
        signal picked(var v)
        implicitWidth: mmRow.implicitWidth + 16
        implicitHeight: 24
        radius: 12
        color: mmArea.containsMouse || pop.opened ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06)
        MouseArea { id: mmArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pop.opened ? pop.close() : pop.open() }
        RowLayout {
            id: mmRow
            anchors.centerIn: parent
            spacing: 2
            Label { text: mm.text; font.pixelSize: 11 }
            Icon { text: "expand_more"; size: 14; color: Theme.subtext }
        }
        QQC.Popup {
            id: pop
            y: mm.height + 4
            x: mm.width - width
            width: 210
            padding: 5
            // a press on the button itself toggles it (doesn't count as "outside")
            closePolicy: QQC.Popup.CloseOnEscape | QQC.Popup.CloseOnPressOutsideParent
            background: Rectangle {
                radius: 10
                color: Qt.rgba(0.12, 0.12, 0.17, 0.98)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.1)
            }
            contentItem: Column {
                spacing: 1
                Repeater {
                    model: mm.options
                    delegate: Rectangle {
                        id: o
                        required property var modelData
                        width: pop.width - 10
                        height: 28
                        radius: 6
                        color: oArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                        MouseArea {
                            id: oArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                pop.close();
                                mm.picked(o.modelData.value);
                            }
                        }
                        RowLayout {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                            spacing: 6
                            Icon { text: "check"; size: 14; color: Theme.text; opacity: o.modelData.chosen ? 1 : 0 }
                            Label { Layout.fillWidth: true; text: o.modelData.label; font.pixelSize: 12 }
                        }
                    }
                }
            }
        }
    }
}
