import QtQuick
import QtQuick.Layouts
import Quickshell

// AI usage, kept simple: your Claude plan limits (this 5-hour window and the week, each with a
// pace note), today's Claude Code activity with the last 7 days, and which model Spotlight
// answers with. Data: Agent.qml (plan limits from the Claude CLI, activity from local logs).
ColumnLayout {
    id: root

    property bool active: false
    property real now: Date.now() // ticks while open, for "resets in" and the pace marks
    property bool pickModel: false

    Layout.fillWidth: true
    spacing: 12

    onActiveChanged: {
        if (!active)
            return;
        now = Date.now();
        // Plan limits: refresh if older than 15 minutes (costs one tiny Haiku request)
        if (!Agent.usageTime || now - Agent.usageTime.getTime() > 15 * 60000)
            Agent.checkUsage();
        Agent.loadOllama();
        pickModel = false;
    }
    Timer {
        running: root.active
        interval: 30000
        repeat: true
        onTriggered: root.now = Date.now()
    }

    function level(used) {
        return used >= 0.9 ? Theme.red : used >= 0.7 ? Theme.yellow : Theme.accent;
    }
    // "claude-opus-5-5" → "Opus 5.5"
    function modelName(id) {
        const m = /claude-([a-z]+)-(\d+)(?:-(\d+))?/.exec(id);
        if (!m)
            return id;
        return m[1].charAt(0).toUpperCase() + m[1].slice(1) + " " + m[2] + (m[3] && m[3].length < 3 ? "." + m[3] : "");
    }
    readonly property var modelColors: [Theme.accent, Theme.accent2, Theme.yellow, Theme.subtext]

    // ================= Header =================
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label { Layout.fillWidth: true; text: "AI usage"; font.pixelSize: 16; font.weight: Font.Bold }
            Label {
                Layout.fillWidth: true
                text: Agent.checkingUsage ? "Checking your Claude plan…"
                    : Agent.usageTime ? "Claude plan  ·  updated " + Qt.formatTime(Agent.usageTime, "HH:mm")
                    : "Claude plan"
                font.pixelSize: 11
                color: Theme.subtext
            }
        }
        HeadButton { // check the plan now
            icon: "refresh"
            spinning: Agent.checkingUsage
            onClicked: Agent.checkUsage()
        }
        HeadButton { // Claude Code in a terminal
            icon: "terminal"
            onClicked: {
                ShellState.openPanel = "";
                Quickshell.execDetached(["kitty", "--directory", Quickshell.env("HOME"), "claude"]);
            }
        }
    }

    // ================= Plan limits =================
    Limit {
        title: "This session"
        span: "5-hour window"
        window: Agent.fiveHour
        length: 5 * 3600 * 1000
    }
    Limit {
        title: "This week"
        span: "7-day window"
        window: Agent.weekly
        length: 7 * 24 * 3600 * 1000
    }

    Line {}

    // ================= Today =================
    Section { text: "Today" }
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: -4
        spacing: 0
        Repeater {
            model: [
                { value: Agent.today ? String(Agent.today.messages) : "–", label: Agent.today && Agent.today.messages === 1 ? "reply" : "replies" },
                { value: Agent.today ? String(Agent.today.sessions) : "–", label: Agent.today && Agent.today.sessions === 1 ? "session" : "sessions" },
                { value: Agent.today ? Agent.tokens(Agent.today.outputTokens) : "–", label: "tokens written" }
            ]
            delegate: ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: 0
                Label { Layout.fillWidth: true; text: modelData.value; font.pixelSize: 20; font.weight: Font.Bold }
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: modelData.label; font.pixelSize: 10; color: Theme.subtext }
            }
        }
    }

    // Which models: one model → a short line; several → a thin split bar + names
    ColumnLayout {
        id: models
        readonly property var list: Agent.today && Agent.today.models
            ? Object.keys(Agent.today.models).map(k => ({ name: root.modelName(k), n: Agent.today.models[k] })).sort((a, b) => b.n - a.n)
            : []
        readonly property int total: list.reduce((t, m) => t + m.n, 0)
        visible: total > 0
        Layout.fillWidth: true
        spacing: 6
        Label {
            visible: models.list.length === 1
            text: models.list.length === 1 ? "All with " + models.list[0].name : ""
            font.pixelSize: 10
            color: Theme.subtext
        }
        Row {
            visible: models.list.length > 1
            Layout.fillWidth: true
            height: 6
            spacing: 2
            Repeater {
                model: models.list
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: Math.max(4, (models.width - 2 * (models.list.length - 1)) * modelData.n / models.total)
                    height: 6
                    radius: 3
                    color: root.modelColors[Math.min(index, 3)]
                }
            }
        }
        Flow {
            visible: models.list.length > 1
            Layout.fillWidth: true
            spacing: 12
            Repeater {
                model: models.list
                delegate: Row {
                    required property var modelData
                    required property int index
                    spacing: 5
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; radius: 3.5; color: root.modelColors[Math.min(index, 3)] }
                    Label { text: modelData.name + "  " + Math.round(100 * modelData.n / models.total) + "%"; font.pixelSize: 10; color: Theme.subtext }
                }
            }
        }
    }

    // Last 7 days (replies per day)
    ColumnLayout {
        id: week
        readonly property var days: Agent.today && Agent.today.week ? Agent.today.week : []
        readonly property int most: Math.max(1, ...days.map(d => d.messages))
        visible: days.length > 0
        Layout.fillWidth: true
        Layout.topMargin: 6
        spacing: 12
        property int hovered: -1 // the day under the mouse: its count shows in the title
        Label {
            readonly property var d: week.hovered >= 0 ? week.days[week.hovered] : null
            text: d ? (week.hovered === week.days.length - 1 ? "Today" : Qt.formatDate(new Date(d.date + "T12:00:00"), "dddd"))
                    + "  ·  " + d.messages.toLocaleString(Qt.locale(), "f", 0) + (d.messages === 1 ? " reply" : " replies")
                : "Replies per day  ·  last 7 days"
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.letterSpacing: 0.3
            color: d ? Theme.text : Theme.subtext
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: week.days
                delegate: ColumnLayout {
                    id: day
                    required property var modelData
                    required property int index
                    readonly property bool isToday: index === week.days.length - 1
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: 3
                    HoverHandler { onHoveredChanged: week.hovered = hovered ? day.index : (week.hovered === day.index ? -1 : week.hovered) }
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 40
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: day.modelData.messages > 0 ? Math.max(4, parent.height * day.modelData.messages / week.most) : 2
                            radius: 4
                            color: day.isToday ? Theme.accent : week.hovered === day.index ? Qt.rgba(1, 1, 1, 0.35) : day.modelData.messages > 0 ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.07)
                        }
                    }
                    Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: day.isToday ? "Today" : Qt.formatDate(new Date(day.modelData.date + "T12:00:00"), "ddd")
                        font.pixelSize: 9
                        font.weight: day.isToday ? Font.DemiBold : Font.Normal
                        color: day.isToday ? Theme.text : Theme.subtext
                    }
                }
            }
        }
    }

    Line {}

    // ================= Spotlight model (folded) =================
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 42
        radius: 10
        color: pickArea.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
        MouseArea { id: pickArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.pickModel = !root.pickModel }
        RowLayout {
            anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
            spacing: 12
            Icon { text: "search"; size: 18; color: Theme.subtext }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Label { Layout.fillWidth: true; text: "Spotlight answers with"; font.pixelSize: 12 }
                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: Agent.selected.label + "  ·  " + Agent.selected.note; font.pixelSize: 10; color: Theme.subtext }
            }
            Icon { text: root.pickModel ? "expand_less" : "expand_more"; size: 18; color: Theme.subtext }
        }
    }
    ColumnLayout {
        visible: root.pickModel
        Layout.fillWidth: true
        spacing: 2
        Repeater {
            model: Agent.agents
            delegate: Rectangle {
                id: opt
                required property var modelData
                readonly property bool chosen: Agent.selectedId === modelData.id
                Layout.fillWidth: true
                implicitHeight: 34
                radius: 8
                color: chosen ? Qt.alpha(Theme.accent, 0.1) : optArea.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent"
                MouseArea {
                    id: optArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Agent.select(opt.modelData.id);
                        root.pickModel = false;
                    }
                }
                RowLayout {
                    anchors { fill: parent; leftMargin: 36; rightMargin: 10 }
                    spacing: 8
                    Label { text: opt.modelData.label; font.pixelSize: 12; font.weight: opt.chosen ? Font.DemiBold : Font.Normal; color: opt.chosen ? Theme.accent : Theme.text }
                    Label { Layout.fillWidth: true; elide: Text.ElideRight; text: opt.modelData.note; font.pixelSize: 10; color: Theme.subtext }
                    Icon { visible: opt.chosen; text: "check"; size: 15; color: Theme.accent }
                }
            }
        }
    }

    // ================= Pieces =================
    component Line: Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 2
        Layout.bottomMargin: 2
        implicitHeight: 1
        color: Theme.border
    }

    component Section: Label {
        font.pixelSize: 11
        font.weight: Font.DemiBold
        font.letterSpacing: 0.3
        color: Theme.subtext
    }

    component HeadButton: BarButton {
        id: hb
        property string icon
        property bool spinning: false
        implicitWidth: 30
        implicitHeight: 30
        radius: 15
        color: Qt.rgba(1, 1, 1, 0.06)
        hoverColor: Qt.rgba(1, 1, 1, 0.12)
        Icon {
            text: hb.icon
            size: 16
            color: Theme.subtext
            RotationAnimation on rotation { running: hb.spinning; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
        }
    }

    // One plan limit: name, %, a bar with an "even pace" mark, when it resets
    component Limit: ColumnLayout {
        id: lim
        property string title
        property string span
        property var window: null
        property real length: 1     // window length in ms
        readonly property real used: window ? Math.min(1, Math.max(0, window.used)) : 0
        // how far into the window we are (where an even pace would put you)
        readonly property real elapsed: window ? Math.min(1, Math.max(0, 1 - (window.resetsAt.getTime() - root.now) / length)) : 0
        readonly property bool fast: window !== null && used > elapsed + 0.1 && used > 0.2
        Layout.fillWidth: true
        spacing: 5
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Label { Layout.alignment: Qt.AlignBaseline; text: lim.title; font.pixelSize: 13; font.weight: Font.DemiBold }
            Label { Layout.alignment: Qt.AlignBaseline; Layout.fillWidth: true; text: lim.span; font.pixelSize: 10; color: Theme.subtext }
            Label {
                Layout.alignment: Qt.AlignBaseline
                text: lim.window ? Math.round(lim.window.used * 100) + "%" : "–"
                font.pixelSize: 18
                font.weight: Font.Bold
                color: !lim.window ? Theme.subtext : lim.used >= 0.7 ? root.level(lim.used) : Theme.text
            }
        }
        Item {
            Layout.fillWidth: true
            implicitHeight: 8
            Rectangle { anchors.fill: parent; radius: 4; color: Qt.rgba(1, 1, 1, 0.08) }
            Rectangle {
                visible: lim.window !== null && lim.used > 0
                width: Math.max(8, parent.width * lim.used)
                height: parent.height
                radius: 4
                color: root.level(lim.used)
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Label {
                Layout.fillWidth: true
                text: !lim.window ? (Agent.checkingUsage ? "Checking…" : "Not checked yet")
                    : "Resets in " + Agent.resetsIn(lim.window.resetsAt) + "  ·  "
                      + (lim.length > 86400000 ? Qt.formatDateTime(lim.window.resetsAt, "ddd HH:mm") : Qt.formatTime(lim.window.resetsAt, "HH:mm"))
                font.pixelSize: 10
                color: Theme.subtext
            }
            Label { // only when it matters: used much more than the time gone by
                visible: lim.fast
                text: "May run out before reset"
                font.pixelSize: 10
                color: Theme.yellow
            }
        }
    }
}
