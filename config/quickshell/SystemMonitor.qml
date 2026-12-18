import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// System monitor (Super+Esc): live CPU / GPU / memory / network / disk / power graphs and the
// busiest processes. Stats stream from scripts/sysmon.py (reads /proc and /sys directly) and a
// long-running nvidia-smi; both only run while the window is open.
FloatingWindow {
    id: win

    title: "System monitor"
    visible: false
    implicitWidth: 1120
    implicitHeight: 840
    color: Theme.surface

    // ---- Settings ----
    property int interval: 500 // ms between samples (250 / 500 / 1000)
    readonly property int historyLength: 120
    property string sortBy: "cpu" // "cpu" | "mem"
    property string filter: ""

    // ---- Latest sample + history ----
    property var s: null
    property var gpu: null
    property var cpuHist: []
    property var memHist: []
    property var gpuHist: []
    property var downHist: []
    property var upHist: []
    property var readHist: []
    property var writeHist: []
    property string hostname: ""
    property string kernel: ""
    property string cpuModel: ""
    property string gpuModel: ""

    function push(arr, v) {
        const a = arr.length >= historyLength ? arr.slice(arr.length - historyLength + 1) : arr.slice();
        a.push(v);
        return a;
    }

    function fmtBytes(b, digits) {
        if (b === undefined || b === null) return "–";
        const u = ["B", "KB", "MB", "GB", "TB"];
        let i = 0;
        while (b >= 1024 && i < u.length - 1) { b /= 1024; i++; }
        return b.toFixed(i === 0 ? 0 : (digits === undefined ? 1 : digits)) + " " + u[i];
    }
    function fmtRate(b) { return fmtBytes(b) + "/s"; }
    function fmtUptime(sec) {
        const d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60);
        return (d ? d + "d " : "") + (d || h ? h + "h " : "") + m + "m";
    }
    // green → yellow → red as a value approaches its limit
    function heat(frac) {
        return frac < 0.6 ? Theme.accent2 : frac < 0.85 ? Theme.yellow : Theme.red;
    }

    function toggle() {
        const t = Hyprland.toplevels.values.find(t => t.title === win.title);
        if (win.visible && t) {
            if (Hyprland.activeToplevel === t) win.visible = false;
            else ShellState.focusWindow(t.address);
        } else {
            // Not open (or closed with Super+W, which doesn't reset `visible`)
            win.visible = false;
            win.visible = true;
        }
    }

    GlobalShortcut {
        name: "monitor"
        description: "System monitor"
        onPressed: win.toggle()
    }

    IpcHandler {
        target: "monitor"
        function toggle(): void { win.toggle(); }
        function status(): string {
            return JSON.stringify({ visible: win.visible, cpu: win.s ? win.s.cpu : null, gpu: win.gpu, samples: win.cpuHist.length });
        }
    }

    // Closed from the title bar / Super+W: stop sampling
    Timer {
        interval: 1000
        running: win.visible
        repeat: true
        onTriggered: if (!Hyprland.toplevels.values.some(t => t.title === win.title) && win.cpuHist.length > 4) win.visible = false
    }

    // ---- Data ----
    Process {
        id: collector
        running: win.visible
        command: ["python3", Quickshell.shellDir + "/scripts/sysmon.py", String(win.interval / 1000)]
        stdout: SplitParser {
            onRead: line => {
                let d;
                try { d = JSON.parse(line); } catch (e) { return; }
                win.s = d;
                win.cpuHist = win.push(win.cpuHist, d.cpu);
                win.memHist = win.push(win.memHist, 100 * d.mem.used / d.mem.total);
                win.downHist = win.push(win.downHist, d.netDown);
                win.upHist = win.push(win.upHist, d.netUp);
                win.readHist = win.push(win.readHist, d.diskRead);
                win.writeHist = win.push(win.writeHist, d.diskWrite);
            }
        }
    }
    onIntervalChanged: if (collector.running) { collector.running = false; collector.running = true; }

    Process {
        id: gpuProc
        running: win.visible
        command: ["nvidia-smi", "--query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw,clocks.gr,name",
            "--format=csv,noheader,nounits", "-lms", String(Math.max(win.interval, 500))]
        stdout: SplitParser {
            onRead: line => {
                const f = line.split(",").map(x => x.trim());
                if (f.length < 7) return;
                win.gpu = { util: +f[0], memUsed: +f[1] * 1048576, memTotal: +f[2] * 1048576, temp: +f[3], power: parseFloat(f[4]) || 0, clock: +f[5] };
                win.gpuModel = f[6].replace(/^NVIDIA /, "");
                win.gpuHist = win.push(win.gpuHist, win.gpu.util);
            }
        }
    }

    Process {
        running: win.visible && win.hostname === ""
        command: ["sh", "-c", "cat /proc/sys/kernel/hostname; uname -r; grep -m1 'model name' /proc/cpuinfo | cut -d: -f2"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n");
                win.hostname = l[0] || "";
                win.kernel = l[1] || "";
                win.cpuModel = (l[2] || "").trim().replace(/\(R\)|\(TM\)|CPU|Processor/g, "").replace(/\s+/g, " ").trim();
            }
        }
    }

    function killProc(pid, force) {
        Quickshell.execDetached(["kill", force ? "-KILL" : "-TERM", String(pid)]);
    }

    // ---- Building blocks ----

    // Line graph with a soft fill, drawn on the GPU (a Canvas repainting every tick cost ~13% of
    // a core). `values` in [0, max]; max = 0 → autoscale. Optional second line in `values2`.
    component Graph: Item {
        id: g
        property var values: []
        property var values2: []
        property real max: 100
        property color color: Theme.accent
        property color color2: Theme.accent2
        property int capacity: win.historyLength
        readonly property real scaleMax: {
            if (max > 0) return max;
            let m = 1024;
            for (const v of values) m = Math.max(m, v);
            for (const v of values2) m = Math.max(m, v);
            return m * 1.15;
        }
        function points(vals, closed) {
            const pts = [];
            if (vals.length < 2) return pts;
            const step = width / (capacity - 1);
            const x0 = width - (vals.length - 1) * step;
            for (let i = 0; i < vals.length; i++)
                pts.push(Qt.point(x0 + i * step, height - 1 - Math.min(vals[i] / scaleMax, 1) * (height - 3)));
            if (closed) {
                pts.push(Qt.point(width, height));
                pts.push(Qt.point(x0, height));
            }
            return pts;
        }

        Repeater {
            model: 3
            Rectangle {
                required property int index
                width: g.width
                height: 1
                y: Math.round(g.height * (index + 1) / 4)
                color: "#0dffffff"
            }
        }

        Repeater {
            model: [{ vals: g.values, col: g.color }, { vals: g.values2, col: g.color2 }]
            Shape {
                id: sh
                required property var modelData
                anchors.fill: parent
                visible: modelData.vals.length > 1
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillGradient: LinearGradient {
                        x1: 0; y1: 0; x2: 0; y2: g.height
                        GradientStop { position: 0; color: Qt.rgba(sh.modelData.col.r, sh.modelData.col.g, sh.modelData.col.b, 0.32) }
                        GradientStop { position: 1; color: Qt.rgba(sh.modelData.col.r, sh.modelData.col.g, sh.modelData.col.b, 0.02) }
                    }
                    PathPolyline { path: g.points(sh.modelData.vals, true) }
                }
                ShapePath {
                    strokeWidth: 1.6
                    strokeColor: sh.modelData.col
                    fillColor: "transparent"
                    joinStyle: ShapePath.RoundJoin
                    PathPolyline { path: g.points(sh.modelData.vals, false) }
                }
            }
        }
    }

    component Card: Rectangle {
        id: card
        default property alias content: inner.data
        property alias actions: actionsRow.data
        property string icon: ""
        property string title: ""
        property string subtitle: ""
        property color tint: Theme.accent
        color: Theme.surface2
        radius: 14
        border.width: 1
        border.color: Theme.border

        RowLayout {
            id: head
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 8
            Rectangle {
                implicitWidth: 26; implicitHeight: 26; radius: 8
                color: Qt.rgba(card.tint.r, card.tint.g, card.tint.b, 0.16)
                Icon { anchors.centerIn: parent; text: card.icon; size: 16; fill: true; color: card.tint }
            }
            Label { text: card.title; font.pixelSize: 13; font.weight: Font.DemiBold }
            Label {
                Layout.fillWidth: true
                text: card.subtitle
                color: Theme.subtext
                font.pixelSize: 11
                elide: Text.ElideRight
            }
            RowLayout { id: actionsRow; spacing: 6 }
        }
        Item {
            id: inner
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; margins: 14; topMargin: 10 }
        }
    }

    // Big number + caption
    component Stat: ColumnLayout {
        property string value: ""
        property string caption: ""
        property color valueColor: Theme.text
        spacing: 0
        Label { text: parent.value; font.pixelSize: 20; font.weight: Font.Bold; color: parent.valueColor; font.features: { "tnum": 1 } }
        Label { text: parent.caption; font.pixelSize: 10; color: Theme.subtext }
    }

    component Meter: Rectangle {
        property real frac: 0
        property color fillColor: win.heat(frac)
        implicitHeight: 6
        radius: height / 2
        color: "#12ffffff"
        Rectangle {
            width: Math.max(parent.height, parent.width * Math.min(Math.max(parent.frac, 0), 1))
            height: parent.height
            radius: parent.radius
            color: parent.fillColor
            visible: parent.frac > 0.003
        }
    }

    component Chip: Rectangle {
        property string text: ""
        property bool active: false
        signal clicked
        implicitWidth: chipLabel.implicitWidth + 18
        implicitHeight: 24
        radius: 8
        color: active ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.2) : chipMouse.containsMouse ? Theme.hover : "transparent"
        border.width: 1
        border.color: active ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.5) : Theme.border
        Label { id: chipLabel; anchors.centerIn: parent; text: parent.text; font.pixelSize: 11; color: parent.active ? Theme.accent : Theme.subtext }
        MouseArea { id: chipMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
    }

    // ---- Layout ----
    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: win.visible = false
        Keys.onPressed: e => {
            if (e.text && /[\w.-]/.test(e.text) && !filterInput.activeFocus) {
                filterInput.forceActiveFocus();
                filterInput.text += e.text;
                e.accepted = true;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Rectangle {
                    implicitWidth: 34; implicitHeight: 34; radius: 10
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Theme.accent }
                        GradientStop { position: 1; color: Theme.accent2 }
                    }
                    Icon { anchors.centerIn: parent; text: "monitoring"; size: 20; color: Theme.accentText }
                }
                ColumnLayout {
                    spacing: 0
                    Label { text: win.hostname || "System"; font.pixelSize: 15; font.weight: Font.Bold }
                    Label {
                        text: "Linux " + win.kernel + (win.s ? "  ·  up " + win.fmtUptime(win.s.uptime) + "  ·  " + win.s.procCount + " processes" : "")
                        font.pixelSize: 11
                        color: Theme.subtext
                    }
                }
                Item { Layout.fillWidth: true }
                Label {
                    text: win.s ? "load  " + win.s.load.map(x => x.toFixed(2)).join("  ") : ""
                    color: Theme.subtext
                    font.pixelSize: 11
                    font.features: { "tnum": 1 }
                }
                Item { implicitWidth: 8 }
                Label { text: "Refresh"; color: Theme.subtext; font.pixelSize: 11 }
                Repeater {
                    model: [250, 500, 1000]
                    Chip {
                        required property int modelData
                        text: modelData < 1000 ? modelData + " ms" : "1 s"
                        active: win.interval === modelData
                        onClicked: win.interval = modelData
                    }
                }
            }

            // Row 1: CPU + GPU
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.preferredHeight: 230
                spacing: 12

                Card {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 3
                    icon: "memory"
                    title: "CPU"
                    subtitle: win.cpuModel
                    tint: Theme.accent

                    RowLayout {
                        anchors.fill: parent
                        spacing: 14
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 8
                            RowLayout {
                                spacing: 22
                                Stat { value: win.s ? Math.round(win.s.cpu) + "%" : "–"; caption: "usage"; valueColor: Theme.accent }
                                Stat {
                                    value: win.s && win.s.cpuTemp !== null ? Math.round(win.s.cpuTemp) + "°" : "–"
                                    caption: "temperature"
                                    valueColor: win.s && win.s.cpuTemp !== null ? win.heat((win.s.cpuTemp - 30) / 65) : Theme.text
                                }
                                Stat { value: win.s ? (win.s.freq / 1000).toFixed(2) : "–"; caption: "GHz avg" }
                            }
                            Graph {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                values: win.cpuHist
                                color: Theme.accent
                            }
                        }
                        // Per-core bars
                        GridLayout {
                            Layout.fillWidth: false
                            Layout.preferredWidth: 270
                            Layout.fillHeight: true
                            columns: 2
                            columnSpacing: 12
                            rowSpacing: 0
                            Repeater {
                                model: win.s ? win.s.cores.length : 0
                                RowLayout {
                                    required property int index
                                    readonly property real v: win.s ? win.s.cores[index] : 0
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 6
                                    Label {
                                        text: String(index).padStart(2, " ")
                                        font.pixelSize: 10
                                        color: Theme.subtext
                                        font.family: "monospace"
                                        Layout.preferredWidth: 14
                                    }
                                    Meter { Layout.fillWidth: true; frac: parent.v / 100; implicitHeight: 5 }
                                    Label {
                                        text: Math.round(parent.v) + "%"
                                        font.pixelSize: 10
                                        color: Theme.subtext
                                        font.features: { "tnum": 1 }
                                        horizontalAlignment: Text.AlignRight
                                        Layout.preferredWidth: 28
                                    }
                                }
                            }
                        }
                    }
                }

                Card {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 2
                    icon: "developer_board"
                    title: "GPU"
                    subtitle: win.gpuModel || "nvidia-smi"
                    tint: Theme.accent2

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 8
                        RowLayout {
                            spacing: 22
                            Stat { value: win.gpu ? win.gpu.util + "%" : "–"; caption: "usage"; valueColor: Theme.accent2 }
                            Stat {
                                value: win.gpu ? win.gpu.temp + "°" : "–"
                                caption: "temperature"
                                valueColor: win.gpu ? win.heat((win.gpu.temp - 30) / 60) : Theme.text
                            }
                            Stat { value: win.gpu ? win.gpu.power.toFixed(1) + " W" : "–"; caption: "power" }
                            Stat { value: win.gpu ? win.gpu.clock : "–"; caption: "MHz" }
                        }
                        Graph {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            values: win.gpuHist
                            color: Theme.accent2
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Label { text: "VRAM"; font.pixelSize: 11; color: Theme.subtext }
                            Meter { Layout.fillWidth: true; frac: win.gpu ? win.gpu.memUsed / win.gpu.memTotal : 0 }
                            Label {
                                text: win.gpu ? win.fmtBytes(win.gpu.memUsed) + " / " + win.fmtBytes(win.gpu.memTotal, 0) : "–"
                                font.pixelSize: 11
                                font.features: { "tnum": 1 }
                            }
                        }
                    }
                }
            }

            // Row 2: memory, network, disk, power
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.preferredHeight: 180
                spacing: 12

                Card {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    icon: "memory_alt"
                    title: "Memory"
                    subtitle: win.s ? win.fmtBytes(win.s.mem.total, 0) : ""
                    tint: "#cba6f7"
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 6
                        RowLayout {
                            spacing: 18
                            Stat { value: win.s ? win.fmtBytes(win.s.mem.used) : "–"; caption: "used"; valueColor: "#cba6f7" }
                            Stat { value: win.s ? win.fmtBytes(win.s.mem.cached) : "–"; caption: "cache" }
                        }
                        Graph { Layout.fillWidth: true; Layout.fillHeight: true; values: win.memHist; color: "#cba6f7" }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Label { text: "Swap"; font.pixelSize: 11; color: Theme.subtext }
                            Meter { Layout.fillWidth: true; frac: win.s && win.s.mem.swapTotal ? win.s.mem.swapUsed / win.s.mem.swapTotal : 0 }
                            Label { text: win.s ? win.fmtBytes(win.s.mem.swapUsed) : "–"; font.pixelSize: 11 }
                        }
                    }
                }

                Card {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    icon: "swap_vert"
                    title: "Network"
                    tint: Theme.accent
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 6
                        RowLayout {
                            spacing: 18
                            Stat { value: win.s ? win.fmtRate(win.s.netDown) : "–"; caption: "↓ download"; valueColor: Theme.accent }
                            Stat { value: win.s ? win.fmtRate(win.s.netUp) : "–"; caption: "↑ upload"; valueColor: Theme.accent2 }
                        }
                        Graph { Layout.fillWidth: true; Layout.fillHeight: true; values: win.downHist; values2: win.upHist; max: 0 }
                    }
                }

                Card {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    icon: "hard_drive"
                    title: "Disk"
                    subtitle: win.s && win.s.nvmeTemp !== null ? "NVMe " + Math.round(win.s.nvmeTemp) + "°" : ""
                    tint: Theme.yellow
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 6
                        RowLayout {
                            spacing: 18
                            Stat { value: win.s ? win.fmtRate(win.s.diskRead) : "–"; caption: "read"; valueColor: Theme.yellow }
                            Stat { value: win.s ? win.fmtRate(win.s.diskWrite) : "–"; caption: "write"; valueColor: "#fab387" }
                        }
                        Graph { Layout.fillWidth: true; Layout.fillHeight: true; values: win.readHist; values2: win.writeHist; max: 0; color: Theme.yellow; color2: "#fab387" }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Label { text: "/"; font.pixelSize: 11; color: Theme.subtext }
                            Meter { Layout.fillWidth: true; frac: win.s ? win.s.disk.used / win.s.disk.total : 0 }
                            Label { text: win.s ? win.fmtBytes(win.s.disk.used, 0) + " / " + win.fmtBytes(win.s.disk.total, 0) : "–"; font.pixelSize: 11 }
                        }
                    }
                }

                Card {
                    Layout.preferredWidth: 180
                    Layout.fillHeight: true
                    icon: win.s && win.s.ac ? "power" : "battery_full"
                    title: "Power"
                    tint: Theme.accent2
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 10
                        Stat {
                            value: win.s && win.s.battery !== null ? win.s.battery + "%" : "–"
                            caption: win.s ? (win.s.ac ? "plugged in" : "on battery") + (win.s.batteryStatus ? " · " + win.s.batteryStatus.toLowerCase() : "") : ""
                            valueColor: win.s && win.s.battery !== null ? win.heat(1 - win.s.battery / 100) : Theme.text
                        }
                        Meter {
                            Layout.fillWidth: true
                            frac: win.s && win.s.battery !== null ? win.s.battery / 100 : 0
                            fillColor: win.s && win.s.battery !== null ? win.heat(1 - win.s.battery / 100) : Theme.accent2
                        }
                        Stat {
                            visible: win.s && win.s.power > 0
                            value: win.s ? win.s.power.toFixed(1) + " W" : ""
                            caption: "battery draw"
                        }
                        Item { Layout.fillHeight: true }
                    }
                }
            }

            // Processes
            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true
                icon: "list"
                title: "Processes"
                subtitle: "click a column to sort · hover a row to end it (right-click: force kill)"
                tint: Theme.accent

                // Filter in the card header
                actions: [
                    Rectangle {
                        implicitWidth: 200
                        implicitHeight: 26
                        radius: 8
                        color: "#12ffffff"
                        border.width: 1
                        border.color: filterInput.activeFocus ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.5) : Theme.border
                        Icon { id: searchIcon; anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter } text: "search"; size: 14; color: Theme.subtext }
                        TextInput {
                            id: filterInput
                            anchors { left: searchIcon.right; right: parent.right; leftMargin: 6; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 12
                            clip: true
                            onTextChanged: win.filter = text.toLowerCase()
                            Keys.onEscapePressed: { if (text) text = ""; else win.visible = false; }
                            Label {
                                visible: !parent.text
                                text: "Filter…"
                                color: Theme.dim
                                font.pixelSize: 12
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                ]

                ColumnLayout {
                    id: procList
                    anchors.fill: parent
                    spacing: 2

                    readonly property var rows: {
                        if (!win.s) return [];
                        let list = win.s.procs;
                        if (win.filter) list = list.filter(p => p.name.toLowerCase().includes(win.filter) || String(p.pid).startsWith(win.filter));
                        if (win.sortBy === "mem") list = list.slice().sort((a, b) => b.mem - a.mem);
                        return list.slice(0, Math.max(1, Math.floor((procList.height - 20) / 26)));
                    }

                    // Column headers
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        Layout.rightMargin: 8
                        spacing: 10
                        Label { text: "PID"; font.pixelSize: 10; color: Theme.subtext; Layout.preferredWidth: 60 }
                        Label { text: "NAME"; font.pixelSize: 10; color: Theme.subtext; Layout.fillWidth: true }
                        Repeater {
                            model: [{ key: "cpu", label: "CPU", w: 200 }, { key: "mem", label: "MEMORY", w: 200 }]
                            Label {
                                required property var modelData
                                text: modelData.label + (win.sortBy === modelData.key ? "  ▾" : "")
                                font.pixelSize: 10
                                font.weight: win.sortBy === modelData.key ? Font.Bold : Font.Medium
                                color: win.sortBy === modelData.key ? Theme.accent : Theme.subtext
                                Layout.preferredWidth: modelData.w
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.sortBy = parent.modelData.key }
                            }
                        }
                        Item { Layout.preferredWidth: 26 }
                    }

                    Repeater {
                        model: procList.rows.length
                        delegate: Rectangle {
                            id: row
                            required property int index
                            readonly property var p: procList.rows[index] || { pid: 0, name: "", cpu: 0, mem: 0 }
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: 7
                            color: rowMouse.containsMouse ? Theme.hover : "transparent"

                            MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 10
                                Label { text: row.p.pid; font.pixelSize: 11; color: Theme.subtext; font.features: { "tnum": 1 }; Layout.preferredWidth: 60 }
                                Label { text: row.p.name; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                RowLayout {
                                    Layout.fillWidth: false
                                    Layout.preferredWidth: 200
                                    spacing: 8
                                    Meter { Layout.fillWidth: true; frac: row.p.cpu / 100; implicitHeight: 4 }
                                    Label { text: row.p.cpu.toFixed(1) + "%"; font.pixelSize: 11; font.features: { "tnum": 1 }; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: 48 }
                                }
                                RowLayout {
                                    Layout.fillWidth: false
                                    Layout.preferredWidth: 200
                                    spacing: 8
                                    Meter { Layout.fillWidth: true; frac: win.s ? row.p.mem / win.s.mem.total * 4 : 0; fillColor: "#cba6f7"; implicitHeight: 4 }
                                    Label { text: win.fmtBytes(row.p.mem, 0); font.pixelSize: 11; font.features: { "tnum": 1 }; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: 58 }
                                }
                                Rectangle {
                                    implicitWidth: 22
                                    implicitHeight: 20
                                    radius: 6
                                    opacity: rowMouse.containsMouse || killMouse.containsMouse ? 1 : 0
                                    color: killMouse.containsMouse ? Qt.rgba(Theme.red.r, Theme.red.g, Theme.red.b, 0.25) : "transparent"
                                    Icon { anchors.centerIn: parent; text: "close"; size: 14; color: Theme.red }
                                    MouseArea {
                                        id: killMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: e => win.killProc(row.p.pid, e.button === Qt.RightButton)
                                    }
                                }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }
        }
    }
}
