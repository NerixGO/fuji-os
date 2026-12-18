import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import Quickshell.Widgets

// Fuji Settings → Displays, in the spirit of macOS: the screens as little monitors with your
// wallpaper (drag to arrange, they snap together), the size of text as pictures, then one quiet list
// of settings for the chosen screen. The bar's Display panel has the quick controls.
ColumnLayout {
    id: page
    spacing: 22

    Component.onCompleted: Displays.refresh()

    readonly property var screens: Displays.monitors
    readonly property var active: screens.filter(m => !m.disabled)
    property string picked: ""
    readonly property string shownName: screens.some(m => m.name === picked) ? picked : (active.length ? active[0].name : (screens.length ? screens[0].name : ""))
    readonly property var shown: screens.find(m => m.name === shownName) || null
    readonly property bool on: shown !== null && !shown.disabled
    readonly property var spec: shown ? Displays.spec(shown) : ({})
    readonly property string wallpaper: Wallpaper.current !== "" ? "file://" + Wallpaper.current : ""

    function nameOf(m) {
        return !m ? "" : Displays.isLaptop(m) ? "Laptop screen" : (m.model || m.description || m.name).replace(/\s+0x\w+$/, "");
    }

    // ================= Arrangement logic =================
    readonly property var rects: active.map(m => {
        const size = Displays.logicalSize(m);
        const p = Displays.positions[m.name];
        return { name: m.name, m: m, x: p ? p.x : m.x, y: p ? p.y : m.y, w: size.w, h: size.h };
    })
    // Where a w×h screen dropped at (x, y) lands: touching another screen, never overlapping; edges and
    // centers pull it in when close
    function snap(x, y, w, h, others) {
        let best = null, bestD = Infinity;
        const pull = 140;
        const consider = (cx, cy) => {
            for (const o of others)
                if (cx < o.x + o.w && cx + w > o.x && cy < o.y + o.h && cy + h > o.y)
                    return;
            const d = Math.hypot(cx - x, cy - y);
            if (d < bestD) {
                bestD = d;
                best = { x: Math.round(cx), y: Math.round(cy) };
            }
        };
        for (const o of others) {
            for (const cx of [o.x - w, o.x + o.w]) {
                let cy = Math.max(o.y - h + 1, Math.min(o.y + o.h - 1, y));
                for (const e of [o.y, o.y + o.h - h, o.y + (o.h - h) / 2])
                    if (Math.abs(cy - e) < pull) { cy = e; break; }
                consider(cx, cy);
            }
            for (const cy of [o.y - h, o.y + o.h]) {
                let cx = Math.max(o.x - w + 1, Math.min(o.x + o.w - 1, x));
                for (const e of [o.x, o.x + o.w - w, o.x + (o.w - w) / 2])
                    if (Math.abs(cx - e) < pull) { cx = e; break; }
                consider(cx, cy);
            }
        }
        return best || { x: Math.round(x), y: Math.round(y) };
    }
    function drop(name, x, y) {
        const me = rects.find(r => r.name === name);
        const others = rects.filter(r => r.name !== name);
        const at = snap(x, y, me.w, me.h, others);
        const all = others.map(r => ({ name: r.name, x: r.x, y: r.y })).concat([{ name: name, x: at.x, y: at.y }]);
        const minX = Math.min(...all.map(r => r.x)), minY = Math.min(...all.map(r => r.y));
        stage.ox += minX * stage.k; // only the dragged screen moves on screen
        stage.oy += minY * stage.k;
        const map = {};
        for (const r of all)
            map[r.name] = { x: r.x - minX, y: r.y - minY };
        Displays.setPositions(map);
    }

    // ================= Screens =================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Label { text: "Screens"; font.pixelSize: 15; font.weight: Font.DemiBold }
            Label {
                Layout.fillWidth: true
                leftPadding: 8
                text: page.active.length > 1 ? "drag to arrange them like on your desk" : ""
                font.pixelSize: 12
                color: Theme.subtext
            }
            TextButton {
                visible: Object.keys(Displays.positions).length > 0
                text: "Arrange automatically"
                onClicked: Displays.clearPositions()
            }
        }

        Item {
            id: stage
            Layout.fillWidth: true
            implicitHeight: 230

            readonly property real minX: Math.min(...page.rects.map(r => r.x))
            readonly property real minY: Math.min(...page.rects.map(r => r.y))
            readonly property real spanW: Math.max(1, Math.max(...page.rects.map(r => r.x + r.w)) - minX)
            readonly property real spanH: Math.max(1, Math.max(...page.rects.map(r => r.y + r.h)) - minY)
            readonly property real totalW: page.rects.reduce((sum, r) => sum + r.w, 0)
            readonly property real totalH: page.rects.reduce((sum, r) => sum + r.h, 0)
            // one zoom for any arrangement, so nothing shrinks while you move things
            readonly property real k: Math.min((width - 40) / Math.max(1, totalW), (height - 40) / Math.max(1, totalH))
            property real ox: 0
            property real oy: 0
            property int lastCount: page.rects.length
            function recenter() {
                ox = (width - spanW * k) / 2 - minX * k;
                oy = (height - spanH * k) / 2 - minY * k;
            }
            function keepInView() {
                const left = ox + minX * k, upper = oy + minY * k;
                if (left < 4 || upper < 4 || left + spanW * k > width - 4 || upper + spanH * k > height - 4)
                    recenter();
            }
            onWidthChanged: recenter()
            Component.onCompleted: recenter()
            Connections {
                target: page
                function onRectsChanged() {
                    if (page.rects.length !== stage.lastCount) {
                        stage.lastCount = page.rects.length;
                        stage.recenter();
                    } else {
                        viewCheck.restart();
                    }
                }
            }
            Timer { id: viewCheck; interval: 260; onTriggered: stage.keepInView() }
            Behavior on ox { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on oy { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            Rectangle { // where the dragged screen will land
                id: ghost
                visible: false
                radius: 8
                color: Qt.rgba(1, 1, 1, 0.06)
                border.width: 2
                border.color: Qt.rgba(1, 1, 1, 0.5)
            }

            Repeater {
                model: page.rects
                delegate: Item {
                    id: mon
                    required property var modelData
                    readonly property bool dragging: dragArea.drag.active
                    readonly property bool chosen: page.shownName === modelData.name
                    x: stage.ox + modelData.x * stage.k
                    y: stage.oy + modelData.y * stage.k
                    width: modelData.w * stage.k
                    height: modelData.h * stage.k
                    z: dragging ? 2 : 1
                    scale: dragging ? 1.02 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Behavior on x { enabled: !mon.dragging; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on y { enabled: !mon.dragging; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                    ClippingRectangle { // the screen, showing your wallpaper
                        anchors.fill: parent
                        anchors.margins: 3 // a gap between screens that touch
                        radius: 8
                        color: "#1c1c26"
                        border.width: mon.chosen ? 2 : 1
                        border.color: mon.chosen ? Qt.rgba(1, 1, 1, 0.85) : Qt.rgba(1, 1, 1, 0.18)
                        Image {
                            anchors.fill: parent
                            source: page.wallpaper
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: 480
                            asynchronous: true
                            opacity: mon.chosen ? 1 : 0.55
                            Behavior on opacity { NumberAnimation { duration: 150 } }
                        }
                        Rectangle { // name
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
                            width: Math.min(parent.width - 12, nameRow.implicitWidth + 16)
                            height: 22
                            radius: 11
                            color: Qt.rgba(0, 0, 0, 0.55)
                            RowLayout {
                                id: nameRow
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, parent.width - 12)
                                spacing: 4
                                Icon { visible: Displays.primary === mon.modelData.name; text: "star"; fill: true; size: 12; color: "white" }
                                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: page.nameOf(mon.modelData.m); font.pixelSize: 11; color: "white" }
                            }
                        }
                    }

                    MouseArea {
                        id: dragArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                        drag.target: page.active.length > 1 ? mon : null
                        drag.threshold: 4
                        function logical() {
                            return { x: (mon.x - stage.ox) / stage.k, y: (mon.y - stage.oy) / stage.k };
                        }
                        onPressed: page.picked = mon.modelData.name
                        onPositionChanged: {
                            if (!drag.active)
                                return;
                            const p = logical();
                            const at = page.snap(p.x, p.y, mon.modelData.w, mon.modelData.h, page.rects.filter(r => r.name !== mon.modelData.name));
                            ghost.x = stage.ox + at.x * stage.k + 3;
                            ghost.y = stage.oy + at.y * stage.k + 3;
                            ghost.width = mon.width - 6;
                            ghost.height = mon.height - 6;
                            ghost.visible = true;
                        }
                        onReleased: {
                            ghost.visible = false;
                            if (Math.abs(mon.x - (stage.ox + mon.modelData.x * stage.k)) < 1 && Math.abs(mon.y - (stage.oy + mon.modelData.y * stage.k)) < 1)
                                return; // a click
                            const p = logical();
                            mon.x = Qt.binding(() => stage.ox + mon.modelData.x * stage.k);
                            mon.y = Qt.binding(() => stage.oy + mon.modelData.y * stage.k);
                            page.drop(mon.modelData.name, p.x, p.y);
                        }
                    }
                }
            }
        }

        // screens that are off (they're not on the desk above)
        Flow {
            visible: page.screens.length > page.active.length
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: page.screens.filter(m => m.disabled)
                delegate: TextButton {
                    required property var modelData
                    text: page.nameOf(modelData) + " (off)"
                    chosen: page.shownName === modelData.name
                    onClicked: page.picked = modelData.name
                }
            }
        }
    }

    // ================= The chosen screen =================
    ColumnLayout {
        visible: page.shown !== null
        Layout.fillWidth: true
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: page.nameOf(page.shown); font.pixelSize: 15; font.weight: Font.DemiBold }
                Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: !page.shown ? "" : page.on ? page.shown.width + " × " + page.shown.height + "  ·  " + Math.round(page.shown.refreshRate) + " Hz  ·  " + page.shown.name : page.shown.name + "  ·  off"
                    font.pixelSize: 12
                    color: Theme.subtext
                }
            }
        }

        // Size of text and apps: pictures from "larger text" to "more space"
        Group {
            visible: page.on
            ColumnLayout {
                Layout.fillWidth: true
                Layout.margins: 14
                spacing: 10
                Label { text: "Size of text and apps"; font.pixelSize: 13 }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Repeater {
                        model: [2, 1.75, 1.5, 1.25, 1]
                        delegate: ColumnLayout {
                            id: sz
                            required property real modelData
                            required property int index
                            readonly property bool chosen: page.shown && Math.abs(page.shown.scale - modelData) < 0.01
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            spacing: 6
                            ClippingRectangle { // a little screen with a window at that size
                                Layout.fillWidth: true
                                implicitHeight: width * 0.56
                                radius: 6
                                color: "#1c1c26"
                                border.width: sz.chosen ? 2 : 1
                                border.color: sz.chosen ? Qt.rgba(1, 1, 1, 0.85) : Qt.rgba(1, 1, 1, 0.15)
                                Image {
                                    anchors.fill: parent
                                    source: page.wallpaper
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize.width: 240
                                    asynchronous: true
                                    opacity: 0.5
                                }
                                Rectangle { // the window
                                    anchors.centerIn: parent
                                    width: parent.width * 0.28 * sz.modelData
                                    height: parent.height * 0.3 * sz.modelData
                                    radius: 3
                                    color: Qt.rgba(0.95, 0.95, 0.97, 0.92)
                                    Rectangle { width: parent.width; height: Math.max(3, parent.height * 0.16); radius: 3; color: Qt.rgba(0.7, 0.7, 0.78, 1) }
                                    Column {
                                        x: 4
                                        y: parent.height * 0.3
                                        spacing: 2 * sz.modelData
                                        Repeater {
                                            model: 3
                                            delegate: Rectangle {
                                                required property int index
                                                width: (parent.parent.width - 8) * (index === 2 ? 0.5 : 0.85)
                                                height: Math.max(1, 1.6 * sz.modelData)
                                                radius: 1
                                                color: Qt.rgba(0.5, 0.5, 0.58, 0.8)
                                            }
                                        }
                                    }
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Displays.setScale(page.shown, sz.modelData) }
                            }
                            Label {
                                Layout.alignment: Qt.AlignHCenter
                                text: sz.index === 0 ? "Larger text" : sz.index === 4 ? "More space" : Math.round(sz.modelData * 100) + "%"
                                font.pixelSize: 11
                                font.weight: sz.chosen ? Font.DemiBold : Font.Normal
                                color: sz.chosen ? Theme.text : Theme.subtext
                            }
                        }
                    }
                }
            }
        }

        // The rest: one quiet list
        Group {
            Row_ {
                visible: page.on && page.shown && Displays.brightness[page.shown.name] !== undefined
                label: "Brightness"
                RowLayout {
                    Layout.preferredWidth: 260
                    spacing: 8
                    Icon { text: "brightness_low"; size: 16; color: Theme.subtext }
                    Slider {
                        Layout.fillWidth: true
                        value: page.shown && Displays.brightness[page.shown.name] !== undefined ? Displays.brightness[page.shown.name] : 0
                        onMoved: v => Displays.setBrightness(page.shown.name, Math.max(0.05, v))
                    }
                    Icon { text: "brightness_high"; size: 16; color: Theme.subtext }
                }
            }
            Row_ {
                visible: page.on
                label: "Resolution"
                PickMenu {
                    options: {
                        if (!page.on)
                            return [];
                        const all = Displays.resolutions(page.shown);
                        const ratio = r => { const [w, h] = r.split("x").map(Number); return w / h; };
                        const native = all.length ? ratio(all[0]) : 16 / 9;
                        const cur = page.shown.width + "x" + page.shown.height;
                        return all.filter(r => Math.abs(ratio(r) - native) < 0.02 || r === cur)
                            .map((r, i) => ({ value: r, label: r.replace("x", " × ") + (i === 0 ? "  (best)" : ""), chosen: r === cur }));
                    }
                    onPicked: v => Displays.setResolution(page.shown, v)
                }
            }
            Row_ {
                visible: page.on && page.shown && Displays.rates(page.shown).length > 1
                label: "Refresh rate"
                PickMenu {
                    options: page.on ? Displays.rates(page.shown).slice().reverse().map(r => ({ value: r.mode, label: r.hz + " Hz", chosen: Math.round(page.shown.refreshRate) === r.hz })) : []
                    onPicked: v => Displays.setRate(page.shown, v)
                }
            }
            Row_ {
                visible: page.on
                label: "Rotation"
                PickMenu {
                    options: [{ value: 0, label: "Standard" }, { value: 1, label: "90°" }, { value: 2, label: "180°" }, { value: 3, label: "270°" }]
                        .map(o => ({ value: o.value, label: o.label, chosen: page.shown && (page.shown.transform || 0) % 4 === o.value }))
                    onPicked: v => Displays.setTransform(page.shown, v)
                }
            }
            Row_ {
                visible: page.on
                label: "Adaptive sync"
                hint: "FreeSync / G-Sync"
                PickMenu {
                    options: [{ value: 0, label: "Off" }, { value: 1, label: "On" }, { value: 2, label: "Only in games" }]
                        .map(o => ({ value: o.value, label: o.label, chosen: (page.spec.vrr || 0) === o.value }))
                    onPicked: v => Displays.setVrr(page.shown, v)
                }
            }
            Row_ {
                visible: page.on && page.screens.length > 1
                label: "Use as"
                PickMenu {
                    options: {
                        if (!page.shown)
                            return [];
                        const me = page.shown.name, mirror = page.spec.mirror || "";
                        const out = [
                            { value: "main", label: "Main screen", chosen: !mirror && Displays.primary === me },
                            { value: "extend", label: "Extended screen", chosen: !mirror && Displays.primary !== me }
                        ];
                        for (const o of page.screens.filter(o => o.name !== me && !o.disabled))
                            out.push({ value: "mirror:" + o.name, label: "Mirror of " + page.nameOf(o), chosen: mirror === o.name });
                        return out;
                    }
                    onPicked: v => {
                        const m = page.shown;
                        if (v.startsWith("mirror:")) {
                            Displays.setMirror(m, v.slice(7));
                            return;
                        }
                        if (page.spec.mirror)
                            Displays.setMirror(m, "");
                        if (v === "main")
                            Displays.setPrimary(m.name);
                        else if (Displays.primary === m.name)
                            Displays.setPrimary("");
                    }
                }
            }
            Row_ {
                label: "Screen on"
                hint: page.on && Displays.enabledCount <= 1 ? "The only screen on" : ""
                Toggle {
                    checked: page.on
                    opacity: page.on && Displays.enabledCount <= 1 ? 0.4 : 1
                    onToggled: Displays.setEnabled(page.shown, !page.on)
                }
            }
        }
    }

    // ================= Night light =================
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 12
        Label { text: "Night light"; font.pixelSize: 15; font.weight: Font.DemiBold }
        Group {
            Row_ {
                label: "Night light"
                hint: Displays.nightAvailable ? "Warmer colors, easier on the eyes in the evening" : "Needs hyprsunset: sudo dnf install hyprsunset"
                Toggle {
                    visible: Displays.nightAvailable
                    checked: Displays.nightMode
                    onToggled: Displays.nightMode = !Displays.nightMode
                }
            }
            Row_ {
                visible: Displays.nightAvailable
                label: "Warmth"
                hint: Displays.temperature + " K"
                RowLayout {
                    Layout.preferredWidth: 260
                    spacing: 8
                    Label { text: "More"; font.pixelSize: 11; color: Theme.subtext }
                    Slider {
                        Layout.fillWidth: true
                        value: (Displays.temperature - 2500) / 4000
                        onMoved: v => Displays.temperature = Math.round((2500 + v * 4000) / 100) * 100
                    }
                    Label { text: "Less"; font.pixelSize: 11; color: Theme.subtext }
                }
            }
        }
    }

    // ================= Pieces =================

    // A rounded group of rows, with thin lines between them
    component Group: Rectangle {
        default property alias rows: groupCol.data
        Layout.fillWidth: true
        implicitHeight: groupCol.implicitHeight
        radius: 12
        color: Qt.rgba(1, 1, 1, 0.04)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.06)
        ColumnLayout {
            id: groupCol
            width: parent.width
            spacing: 0
        }
    }

    // One row of a group: label (and hint) on the left, its control on the right
    component Row_: Item {
        id: row
        property string label
        property string hint: ""
        default property alias control: rowCtl.data
        Layout.fillWidth: true
        implicitHeight: Math.max(48, rowTexts.implicitHeight + 20)
        Rectangle { // line above (not on the first visible row)
            visible: row.y > 0
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 14 }
            height: 1
            color: Qt.rgba(1, 1, 1, 0.06)
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
            spacing: 12
            ColumnLayout {
                id: rowTexts
                Layout.fillWidth: true
                spacing: 1
                Label { Layout.fillWidth: true; text: row.label; font.pixelSize: 13 }
                Label { visible: row.hint !== ""; Layout.fillWidth: true; elide: Text.ElideRight; text: row.hint; font.pixelSize: 11; color: Theme.subtext }
            }
            RowLayout { id: rowCtl; spacing: 8 }
        }
    }

    // A value with ⌄: click for the list of choices
    component PickMenu: Rectangle {
        id: pm
        property var options: [] // [{ value, label, chosen }]
        signal picked(var v)
        readonly property var current: options.find(o => o.chosen) || null
        implicitWidth: Math.max(150, pmRow.implicitWidth + 24)
        implicitHeight: 30
        radius: 8
        color: pmArea.containsMouse || menu.opened ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(1, 1, 1, 0.06)
        MouseArea { id: pmArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: menu.opened ? menu.close() : menu.open() }
        RowLayout {
            id: pmRow
            anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
            spacing: 6
            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: pm.current ? pm.current.label : "—"; font.pixelSize: 12 }
            Icon { text: "unfold_more"; size: 15; color: Theme.subtext }
        }
        QQC.Popup {
            id: menu
            y: pm.height + 4
            width: Math.max(pm.width, 200)
            x: pm.width - width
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
                    model: pm.options
                    delegate: Rectangle {
                        id: opt
                        required property var modelData
                        width: menu.width - 10
                        height: 30
                        radius: 6
                        color: optArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                        MouseArea {
                            id: optArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                menu.close();
                                pm.picked(opt.modelData.value);
                            }
                        }
                        RowLayout {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 10 }
                            spacing: 6
                            Icon { text: "check"; size: 15; color: Theme.text; opacity: opt.modelData.chosen ? 1 : 0 }
                            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: opt.modelData.label; font.pixelSize: 12 }
                        }
                    }
                }
            }
        }
    }

    // Plain small text button
    component TextButton: Rectangle {
        id: tbtn
        property string text
        property bool chosen: false
        signal clicked
        implicitWidth: tbLabel.implicitWidth + 22
        implicitHeight: 28
        width: implicitWidth
        height: implicitHeight
        radius: 8
        color: chosen ? Qt.rgba(1, 1, 1, 0.13) : tbArea.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.05)
        MouseArea { id: tbArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tbtn.clicked() }
        Label { id: tbLabel; anchors.centerIn: parent; text: tbtn.text; font.pixelSize: 12 }
    }
}
