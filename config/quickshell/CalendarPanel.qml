import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts

// The calendar (click the clock). Left: the month and the chosen day. Right: one thing at a time:
// what's coming up, an event's details, the editor, or your calendars. The weather button swaps the
// body for the forecast. Lists scroll, so the panel keeps its size however many events there are.
// Backend: GCal.qml (Google account, calendars by link, events on this computer).
ColumnLayout {
    id: root

    property bool active: false
    property date shown: new Date()     // month on screen
    property date selected: new Date()  // the chosen day (also the editor's date)
    readonly property date today: new Date()

    // Right side: "upcoming" | "details" | "edit" | "calendars"
    property string side: "upcoming"
    property bool weather: false
    property var viewing: null          // event in "details"
    property var editing: null          // event in "edit" ({} = new)
    property bool confirmDelete: false
    property string backTo: "upcoming"  // where ← goes from an event opened in search
    property string query: ""
    readonly property var results: side === "search" ? GCal.search(query) : []
    readonly property var resultDays: {
        const d = {};
        for (const e of results)
            d[GCal.isoDate(GCal.startOf(e))] = true;
        return d;
    }
    property bool pickUntil: false      // editor: the next click on the month sets the repeat's end
    readonly property bool wide: side === "edit" && !weather // the editor gets more room

    readonly property var dayEvents: GCal.onDay(GCal.monthEvents, selected)
    readonly property int todayCount: GCal.onDay(GCal.upcoming, today).length
    readonly property int bodyHeight: 500 // the calendar's height in every mode (lists scroll inside)

    // Upcoming (without the "up next" one), grouped by day: [{ header, event }]
    readonly property var agenda: {
        const now = new Date();
        const rows = [];
        let last = "";
        for (const e of GCal.upcoming) {
            if (GCal.endOf(e) <= now || e === GCal.next)
                continue;
            const d = GCal.startOf(e) < now ? now : GCal.startOf(e);
            const key = GCal.isoDate(d);
            rows.push({ header: key === last ? "" : dayName(d), event: e });
            last = key;
            if (rows.length >= 120)
                break;
        }
        return rows;
    }

    function sameDay(a, b) {
        return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
    }
    function daysFromToday(d) {
        const t = new Date();
        return Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(t.getFullYear(), t.getMonth(), t.getDate())) / 86400000);
    }
    function dayName(d) {
        const n = daysFromToday(d);
        return n === 0 ? "Today" : n === 1 ? "Tomorrow" : n === -1 ? "Yesterday" : Qt.formatDate(d, "dddd d MMMM");
    }
    function relTime(e) {
        const now = new Date(), s = GCal.startOf(e);
        if (s <= now)
            return "now";
        const min = Math.round((s - now) / 60000);
        if (min < 60)
            return "in " + min + " min";
        const n = daysFromToday(s);
        if (n === 0)
            return "in " + Math.round(min / 60) + " h";
        return n === 1 ? "tomorrow" : "in " + n + " days";
    }
    function lengthText(m) {
        return (m >= 60 ? Math.floor(m / 60) + " h" : "") + (m % 60 ? (m >= 60 ? " " : "") + m % 60 + " min" : "");
    }
    function hhmm(m) {
        m = ((m % 1440) + 1440) % 1440;
        return String(Math.floor(m / 60)).padStart(2, "0") + ":" + String(m % 60).padStart(2, "0");
    }
    function loadShownMonth() {
        GCal.loadMonth(GCal.isoDate(new Date(shown.getFullYear(), shown.getMonth(), -6)), GCal.isoDate(new Date(shown.getFullYear(), shown.getMonth() + 1, 7)));
    }
    function goToDay(d) {
        selected = d;
        if (d.getMonth() !== shown.getMonth() || d.getFullYear() !== shown.getFullYear())
            shown = new Date(d.getFullYear(), d.getMonth(), 1);
    }

    function openSearch() {
        side = "search";
        backTo = "upcoming";
        GCal.loadSearch();
        searchFocus.restart();
    }
    function openEvent(e) {
        backTo = side === "search" ? "search" : side === "details" ? backTo : "upcoming";
        goToDay(GCal.startOf(e));
        viewing = e;
        confirmDelete = false;
        side = "details";
    }
    function newEvent(day, copyOf) {
        if (day)
            goToDay(day);
        editing = {};
        editor.load(copyOf || null, true);
        confirmDelete = false;
        side = "edit";
    }
    function editEvent(e) {
        editing = e;
        editor.load(e, false);
        confirmDelete = false;
        side = "edit";
    }
    function closeSide() {
        side = backTo;
        backTo = "upcoming";
        viewing = null;
        editing = null;
        confirmDelete = false;
        pickUntil = false;
    }

    Layout.fillWidth: true
    spacing: 12

    onActiveChanged: {
        if (active) {
            shown = new Date();
            selected = new Date();
            weather = false;
            backTo = "upcoming";
            query = "";
            closeSide();
            GCal.loadSearch(); // tags for the editor, results ready for search
            GCal.refresh();
            loadShownMonth();
        }
    }
    onShownChanged: if (active) loadShownMonth()
    Connections {
        target: Weather
        function onEnabledChanged() {
            if (!Weather.enabled)
                root.weather = false;
        }
    }
    Timer { id: searchFocus; interval: 80; onTriggered: searchField.focusInput() }

    // ================= Header =================
    // Left: the two views as tabs + one line about today. Right: that view's actions.
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 2
        Layout.leftMargin: 4
        Layout.rightMargin: 2
        spacing: 10

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 12

            Item { // tabs with a sliding underline
                id: viewTabs
                implicitWidth: tabRow.implicitWidth
                implicitHeight: tabRow.implicitHeight + 6
                Row {
                    id: tabRow
                    spacing: 28
                    ViewTab { id: calTab; text: "Calendar"; chosen: !root.weather; onClicked: root.weather = false }
                    ViewTab {
                        id: wxTab
                        visible: Weather.enabled
                        text: "Weather"
                        extra: Weather.current ? Math.round(Weather.current.temp) + "°" : ""
                        chosen: root.weather
                        onClicked: root.weather = true
                    }
                }
                Rectangle {
                    readonly property Item target: root.weather ? wxTab : calTab
                    x: target.x
                    width: target.labelWidth
                    y: viewTabs.height - 3
                    height: 3
                    radius: 1.5
                    color: Theme.accent
                    Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                }
            }
            RowLayout { // one line about today
                Layout.fillWidth: true
                spacing: 6
                Icon { text: root.weather ? "location_on" : "today"; size: 15; color: Theme.subtext }
                Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.weather
                        ? (Weather.location ? Weather.location.name + "   ·   " : "") + (Weather.current ? Weather.describe(Weather.current.code) + "   ·   updated " + Qt.formatTime(Weather.updated, "HH:mm") : "")
                        : Qt.formatDate(root.today, "dddd d MMMM") + "   ·   " + (root.todayCount === 0 ? "nothing planned today" : root.todayCount + (root.todayCount === 1 ? " event today" : " events today"))
                    font.pixelSize: 12
                    color: Theme.subtext
                }
            }
        }

        // ---- Calendar actions ----
        Rectangle { // looks like a search field; opens search
            visible: !root.weather
            implicitWidth: 240
            implicitHeight: 38
            radius: 19
            color: root.side === "search" ? Qt.alpha(Theme.accent, 0.16) : searchArea.containsMouse ? Theme.hover : Theme.card
            border.width: 1
            border.color: root.side === "search" ? Qt.alpha(Theme.accent, 0.6) : Theme.cardBorder
            Behavior on color { ColorAnimation { duration: 120 } }
            MouseArea { id: searchArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.side === "search" ? root.closeSide() : root.openSearch() }
            RowLayout {
                anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                spacing: 8
                Icon { text: "search"; size: 17; color: root.side === "search" ? Theme.accent : Theme.subtext }
                Label { Layout.fillWidth: true; text: root.side === "search" ? "Close search" : "Search events"; font.pixelSize: 12; color: Theme.subtext }
            }
        }
        IconAction {
            visible: !root.weather
            icon: "tune"
            chosen: root.side === "calendars"
            onClicked: root.side === "calendars" ? root.closeSide() : root.side = "calendars"
        }
        BarButton {
            visible: !root.weather
            implicitWidth: newRow.implicitWidth + 34
            implicitHeight: 38
            radius: 19
            color: Theme.accent
            hoverColor: Qt.lighter(Theme.accent, 1.12)
            onClicked: root.newEvent(root.selected, null)
            RowLayout {
                id: newRow
                spacing: 6
                Icon { text: "add"; size: 18; color: Theme.accentText }
                Label { text: "New event"; font.pixelSize: 12; font.weight: Font.Bold; color: Theme.accentText }
            }
        }

        // ---- Weather actions ----
        BarButton {
            visible: root.weather
            implicitWidth: placeRow.implicitWidth + 34
            implicitHeight: 38
            radius: 19
            color: Theme.card
            hoverColor: Theme.hover
            border.width: 1
            border.color: Theme.cardBorder
            onClicked: weatherView.choosing = !weatherView.choosing
            RowLayout {
                id: placeRow
                spacing: 6
                Icon { text: "location_on"; size: 17; fill: true; color: Theme.accent }
                Label { text: Weather.location ? Weather.location.name : "Set location"; font.pixelSize: 12; font.weight: Font.DemiBold }
                Label { text: "Change"; font.pixelSize: 11; color: Theme.subtext }
            }
        }
        IconAction {
            visible: root.weather
            icon: "refresh"
            spinning: Weather.loading
            onClicked: Weather.refresh()
        }
    }

    Rectangle { // under the header
        Layout.fillWidth: true
        Layout.topMargin: 2
        Layout.bottomMargin: 4
        implicitHeight: 1
        color: Theme.border
    }

    // ================= Weather =================
    WeatherPanel {
        id: weatherView
        visible: root.weather
        Layout.fillWidth: true
        Layout.preferredHeight: root.bodyHeight
        active: root.active && root.weather
    }

    // ================= Calendar =================
    RowLayout {
        visible: !root.weather
        Layout.fillWidth: true
        Layout.preferredHeight: root.bodyHeight
        spacing: 14

        // ---------- Left: month + the chosen day ----------
        ColumnLayout {
            id: leftCol
            Layout.fillHeight: true
            Layout.preferredWidth: 300
            Layout.maximumWidth: 300
            Layout.alignment: Qt.AlignTop
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                spacing: 2
                Label { Layout.fillWidth: true; text: Qt.formatDate(root.shown, "MMMM yyyy"); font.pixelSize: 14; font.weight: Font.DemiBold }
                SmallButton {
                    visible: root.shown.getMonth() !== root.today.getMonth() || root.shown.getFullYear() !== root.today.getFullYear() || !root.sameDay(root.selected, root.today)
                    text: "Today"
                    onClicked: root.goToDay(new Date())
                }
                SmallButton { icon: "chevron_left"; onClicked: root.shown = new Date(root.shown.getFullYear(), root.shown.getMonth() - 1, 1) }
                SmallButton { icon: "chevron_right"; onClicked: root.shown = new Date(root.shown.getFullYear(), root.shown.getMonth() + 1, 1) }
            }

            QQC.DayOfWeekRow {
                Layout.fillWidth: true
                locale: grid.locale
                spacing: 0
                delegate: Label {
                    required property string shortName
                    text: shortName.slice(0, 2)
                    color: Theme.subtext
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                }
            }

            QQC.MonthGrid {
                id: grid
                Layout.fillWidth: true
                Layout.preferredHeight: 6 * 40
                month: root.shown.getMonth()
                year: root.shown.getFullYear()
                locale: Qt.locale("en_GB") // weeks start on Monday
                spacing: 0

                delegate: Item {
                    id: cell
                    required property var model
                    readonly property bool isToday: model.today
                    readonly property bool isSelected: root.sameDay(model.date, root.selected)
                    readonly property bool inMonth: model.month === grid.month
                    readonly property var events: inMonth ? GCal.onDay(GCal.monthEvents, model.date) : []
                    readonly property bool repeatsHere: root.side === "edit" && !isSelected && editor.preview[GCal.isoDate(model.date)] === true
                    readonly property bool isUntil: root.side === "edit" && editor.ends === "until" && editor.freq !== "none" && root.sameDay(model.date, editor.until)
                    readonly property bool beforeStart: root.pickUntil && model.date < root.selected
                    readonly property bool searchHit: root.side === "search" && root.resultDays[GCal.isoDate(model.date)] === true
                    implicitWidth: 42
                    implicitHeight: 40

                    Rectangle { // today: filled circle; chosen day: ring
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -3
                        width: 32
                        height: 32
                        radius: 16
                        color: cell.isToday ? Theme.accent : cell.repeatsHere || cell.searchHit ? Qt.alpha(Theme.accent, 0.16) : cellArea.containsMouse ? (root.pickUntil ? Qt.alpha(Theme.accent2, 0.3) : Theme.hover) : "transparent"
                        border.width: cell.isSelected && !cell.isToday ? 2 : cell.isUntil ? 2 : cell.repeatsHere || cell.searchHit ? 1 : 0
                        border.color: cell.isUntil ? Theme.accent2 : cell.repeatsHere || cell.searchHit ? Qt.alpha(Theme.accent, 0.45) : Theme.accent
                        opacity: cell.beforeStart ? 0.35 : 1
                    }
                    Label {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -3
                        text: cell.model.day
                        font.pixelSize: 13
                        font.weight: cell.isToday || cell.isSelected ? Font.Bold : Font.Normal
                        color: cell.isToday ? Theme.accentText : cell.inMonth ? Theme.text : Theme.dim
                    }
                    Row { // up to 3 dots
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        spacing: 2
                        Repeater {
                            model: cell.events.slice(0, 3)
                            delegate: Rectangle {
                                required property var modelData
                                width: 4
                                height: 4
                                radius: 2
                                color: GCal.colorOf(modelData)
                            }
                        }
                    }
                    MouseArea {
                        id: cellArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        // While editing a click sets the event's date; otherwise it shows that day
                        onClicked: {
                            if (root.pickUntil) {
                                if (cell.model.date >= root.selected)
                                    editor.until = new Date(cell.model.date.getFullYear(), cell.model.date.getMonth(), cell.model.date.getDate());
                                root.pickUntil = false;
                                return;
                            }
                            root.goToDay(cell.model.date);
                            if (root.side === "details")
                                root.closeSide();
                        }
                        onDoubleClicked: if (root.side !== "edit") root.newEvent(cell.model.date, null)
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.topMargin: 2; implicitHeight: 1; color: Theme.border }

            RowLayout {
                Layout.fillWidth: true
                Label { Layout.fillWidth: true; text: root.dayName(root.selected); font.pixelSize: 12; font.weight: Font.DemiBold }
                Label { visible: root.dayEvents.length > 0; text: root.dayEvents.length; font.pixelSize: 10; color: Theme.subtext }
            }
            Label {
                visible: root.dayEvents.length === 0
                text: "Free  ·  double-click a day to add"
                font.pixelSize: 11
                color: Theme.subtext
            }
            ScrollList { // the chosen day: fills the rest of the column
                visible: root.dayEvents.length > 0
                Layout.fillHeight: true
                maxHeight: 9999
                Repeater {
                    model: root.dayEvents
                    delegate: EventLine {
                        required property var modelData
                        event: modelData
                    }
                }
            }
            Item { visible: root.dayEvents.length === 0; Layout.fillHeight: true }
        }

        Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: Theme.border }

        // ---------- Right: upcoming / details / editor / calendars ----------
        Item {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            Layout.fillHeight: true
            implicitHeight: root.bodyHeight

            ColumnLayout {
                id: sideStack
                anchors { left: parent.left; right: parent.right; top: parent.top }
                spacing: 8

                // ===== Upcoming =====
                ColumnLayout {
                    visible: root.side === "upcoming"
                    Layout.fillWidth: true
                    spacing: 6

                    // Up next: one compact card
                    Rectangle {
                        id: nextCard
                        visible: GCal.next !== null
                        Layout.fillWidth: true
                        implicitHeight: 48
                        radius: 12
                        readonly property color tint: GCal.next ? GCal.colorOf(GCal.next) : Theme.accent
                        color: Qt.alpha(tint, nextArea.containsMouse ? 0.2 : 0.12)
                        border.width: 1
                        border.color: Qt.alpha(tint, 0.35)
                        MouseArea {
                            id: nextArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openEvent(GCal.next)
                        }
                        RowLayout {
                            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                            spacing: 10
                            Rectangle { implicitWidth: 4; implicitHeight: 30; radius: 2; color: nextCard.tint }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: GCal.next ? GCal.next.title : ""; font.pixelSize: 13; font.weight: Font.DemiBold }
                                Label {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: GCal.next ? root.dayName(GCal.startOf(GCal.next)) + "  ·  " + GCal.timeRange(GCal.next) + (GCal.next.location ? "  ·  " + GCal.next.location : "") : ""
                                    font.pixelSize: 11
                                    color: Theme.subtext
                                }
                            }
                            Rectangle {
                                implicitWidth: relLabel.implicitWidth + 16
                                implicitHeight: 22
                                radius: 11
                                color: Qt.alpha(nextCard.tint, 0.2)
                                Label { id: relLabel; anchors.centerIn: parent; text: GCal.next ? root.relTime(GCal.next) : ""; font.pixelSize: 10; font.weight: Font.Bold; color: nextCard.tint }
                            }
                        }
                    }

                    RowLayout {
                        id: comingHeader
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        Label { Layout.fillWidth: true; text: "Coming up"; font.pixelSize: 12; font.weight: Font.DemiBold }
                        Label { visible: root.agenda.length > 0; text: root.agenda.length + (root.agenda.length === 1 ? " event" : " events") + " · 30 days"; font.pixelSize: 10; color: Theme.subtext }
                    }
                    Label {
                        visible: root.agenda.length === 0
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: GCal.next ? "Nothing else in the next 30 days" : "Nothing planned. Press New or double-click a day."
                        font.pixelSize: 11
                        color: Theme.subtext
                    }
                    // Dense agenda: fills the height of the month column, then scrolls
                    ScrollList {
                        visible: root.agenda.length > 0
                        maxHeight: Math.max(160, leftCol.height - (GCal.next ? nextCard.height + 6 : 0) - comingHeader.height - 14
                            - (GCal.signInExpired ? 40 : 0) - GCal.warnings.length * 18)
                        spacing: 0
                        Repeater {
                            model: root.agenda
                            delegate: ColumnLayout {
                                id: agRow
                                required property var modelData
                                required property int index
                                Layout.fillWidth: true
                                spacing: 0
                                RowLayout { // day heading with a hairline
                                    visible: agRow.modelData.header !== ""
                                    Layout.fillWidth: true
                                    Layout.topMargin: agRow.index === 0 ? 0 : 6
                                    Layout.bottomMargin: 2
                                    spacing: 8
                                    Label {
                                        text: agRow.modelData.header.toUpperCase()
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        font.letterSpacing: 1
                                        color: agRow.modelData.header === "Today" || agRow.modelData.header === "Tomorrow" ? Theme.accent : Theme.subtext
                                    }
                                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }
                                }
                                AgendaLine { event: agRow.modelData.event }
                            }
                        }
                    }
                    BarButton { // Google sign-in ran out (test-mode apps: every 7 days)
                        visible: GCal.signInExpired
                        Layout.fillWidth: true
                        implicitHeight: 34
                        radius: 10
                        color: Qt.alpha(Theme.yellow, 0.14)
                        hoverColor: Qt.alpha(Theme.yellow, 0.24)
                        onClicked: GCal.setupSync(true)
                        Icon { text: "sync_problem"; size: 15; color: Theme.yellow }
                        Label { text: "Google sign-in expired · sign in again"; font.pixelSize: 11; color: Theme.yellow }
                    }
                    Repeater { // problems with a calendar (offline etc.)
                        model: GCal.warnings
                        delegate: Label {
                            required property string modelData
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: "⚠ " + modelData
                            font.pixelSize: 10
                            color: Theme.yellow
                        }
                    }
                }

                // ===== Search =====
                ColumnLayout {
                    visible: root.side === "search"
                    Layout.fillWidth: true
                    spacing: 9

                    SideHeader { title: "Search" }
                    Field {
                        id: searchField
                        icon: "search"
                        placeholder: "Name, place, notes, #tag, date (fri, 3 oct, 2026-10)…"
                        onTextChanged: root.query = text
                    }
                    Flow { // tags: click to filter
                        visible: GCal.allTags.length > 0
                        Layout.fillWidth: true
                        spacing: 5
                        Repeater {
                            model: GCal.allTags.slice(0, 14)
                            delegate: TagChip {
                                required property var modelData
                                tag: modelData.name
                                count: modelData.count
                                chosen: root.query.toLowerCase().split(/\s+/).indexOf("#" + modelData.name.toLowerCase()) >= 0
                                onClicked: {
                                    const word = "#" + modelData.name.toLowerCase();
                                    const words = searchField.text.split(/\s+/).filter(w => w !== "");
                                    const i = words.map(w => w.toLowerCase()).indexOf(word);
                                    if (i >= 0)
                                        words.splice(i, 1);
                                    else
                                        words.push("#" + modelData.name);
                                    searchField.text = words.join(" ") + (words.length ? " " : "");
                                    searchField.focusInput();
                                }
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            Layout.fillWidth: true
                            text: root.query.trim() === "" ? (GCal.searchLoaded ? GCal.searchIndex.length + " events from a year ago to 2 years ahead" : "Loading…")
                                : root.results.length === 0 ? "Nothing found" : root.results.length + (root.results.length === 1 ? " result" : " results")
                            font.pixelSize: 11
                            color: Theme.subtext
                        }
                    }
                    ScrollList {
                        visible: root.results.length > 0
                        maxHeight: Math.max(200, leftCol.height - 130)
                        spacing: 0
                        Repeater {
                            model: root.results
                            delegate: ColumnLayout {
                                id: srRow
                                required property var modelData
                                required property int index
                                readonly property string month: Qt.formatDate(GCal.startOf(modelData), "MMMM yyyy")
                                Layout.fillWidth: true
                                spacing: 0
                                RowLayout {
                                    visible: srRow.index === 0 || Qt.formatDate(GCal.startOf(root.results[srRow.index - 1]), "MMMM yyyy") !== srRow.month
                                    Layout.fillWidth: true
                                    Layout.topMargin: srRow.index === 0 ? 0 : 6
                                    Layout.bottomMargin: 2
                                    spacing: 8
                                    Label { text: srRow.month.toUpperCase(); font.pixelSize: 10; font.weight: Font.Bold; font.letterSpacing: 1; color: Theme.subtext }
                                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }
                                }
                                AgendaLine { event: srRow.modelData; showDate: true }
                            }
                        }
                    }
                }

                // ===== Details =====
                ColumnLayout {
                    id: details
                    visible: root.side === "details" && root.viewing !== null
                    readonly property var ev: root.viewing
                    readonly property bool editable: ev !== null && GCal.canEdit(ev)
                    Layout.fillWidth: true
                    spacing: 10

                    SideHeader { title: "Event" }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        Rectangle { implicitWidth: 5; Layout.fillHeight: true; radius: 2.5; color: details.ev ? GCal.colorOf(details.ev) : Theme.accent }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: details.ev ? details.ev.title : ""; font.pixelSize: 18; font.weight: Font.Bold }
                            Label {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                text: details.ev ? Qt.formatDate(GCal.startOf(details.ev), "dddd d MMMM yyyy") + "  ·  " + root.relTime(details.ev) : ""
                                font.pixelSize: 12
                                color: Theme.subtext
                            }
                        }
                    }
                    Card {
                        DetailRow {
                            icon: "schedule"
                            text: details.ev ? (details.ev.allDay ? "All day" : GCal.timeRange(details.ev) + "   (" + root.lengthText(Math.round((GCal.endOf(details.ev) - GCal.startOf(details.ev)) / 60000)) + ")") : ""
                        }
                        DetailRow {
                            visible: details.ev !== null && (!!details.ev.rrule || (!!details.ev.repeat && details.ev.repeat !== "none"))
                            icon: "repeat"
                            text: details.ev ? GCal.describeRule(details.ev.rrule || "FREQ=" + String(details.ev.repeat).toUpperCase(), GCal.seriesStartOf(details.ev)) : ""
                        }
                        DetailRow { visible: details.ev !== null && !!details.ev.location; icon: "location_on"; text: details.ev ? details.ev.location || "" : "" }
                        DetailRow {
                            visible: details.ev !== null && (details.ev.reminders || []).length > 0
                            icon: "notifications"
                            text: details.ev ? GCal.remindersText(details.ev.reminders, details.ev.allDay) : ""
                        }
                        RowLayout {
                            visible: details.ev !== null && (details.ev.tags || []).length > 0
                            Layout.fillWidth: true
                            spacing: 10
                            Icon { text: "sell"; size: 17; color: Theme.subtext }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 5
                                Repeater {
                                    model: details.ev ? details.ev.tags || [] : []
                                    delegate: TagChip {
                                        required property string modelData
                                        tag: modelData
                                        onClicked: { // all events with this tag
                                            root.openSearch();
                                            searchField.text = "#" + modelData + " ";
                                        }
                                    }
                                }
                            }
                        }
                        DetailRow {
                            icon: "calendar_month"
                            dot: details.ev ? GCal.colorOf(details.ev) : "transparent"
                            text: details.ev ? (details.ev.calendar || "This computer") + (details.ev.importance && details.ev.importance !== "normal" ? "  ·  " + details.ev.importance : "") : ""
                        }
                        DetailRow {
                            visible: details.ev !== null && !!details.ev.description
                            icon: "notes"
                            text: details.ev ? details.ev.description || "" : ""
                            maxLines: 8
                            dimmed: true
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        ActButton { visible: details.editable; icon: "edit"; text: "Edit"; onClicked: root.editEvent(details.ev) }
                        ActButton { visible: details.ev !== null; icon: "content_copy"; text: "Duplicate"; onClicked: root.newEvent(GCal.startOf(details.ev), details.ev) }
                        ActButton {
                            visible: !details.editable && details.ev !== null && !!details.ev.webLink
                            icon: "open_in_new"
                            text: "Open"
                            onClicked: Qt.openUrlExternally(details.ev.webLink)
                        }
                        Item { Layout.fillWidth: true }
                        DeleteButton { visible: details.editable; onConfirmed: GCal.remove(details.ev) }
                    }
                    Label {
                        visible: details.ev !== null && !details.editable
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: "Read-only: this calendar was added by its link."
                        font.pixelSize: 10
                        color: Theme.subtext
                    }
                }

                // ===== Editor =====
                ColumnLayout {
                    id: editor
                    visible: root.side === "edit"
                    Layout.fillWidth: true
                    spacing: 10

                    property bool allDay: false
                    property int start: 9 * 60
                    property int end: 10 * 60
                    property string importance: "normal"
                    property string target: "local"
                    property bool recurringSeries: false // editing a repeating event: changes apply to all
                    property var tags: []
                    property var reminders: []
                    property string origReminders: "[]"

                    // Repeat
                    property string freq: "none"         // none / daily / weekly / monthly / yearly / custom
                    property string lastFreq: "weekly"   // what the Repeat switch turns back on
                    property int interval: 1
                    property var days: []                // weekly: ["MO", "WE"]
                    property string monthMode: "day"     // monthly: day (on the 14th) / nth (2nd Tue) / last (last Tue)
                    property string ends: "never"        // never / until / count
                    property date until: new Date()
                    property int count: 10
                    property string origRule: ""
                    property bool origCustom: false

                    readonly property bool isNew: root.editing !== null && root.editing.id === undefined
                    readonly property int length: end - start
                    readonly property bool canRepeat: target !== "google-web"
                    readonly property string dayCode: GCal.dayCodes[root.selected.getDay()]
                    readonly property int dayOfMonth: root.selected.getDate()
                    readonly property int nthOfMonth: Math.ceil(dayOfMonth / 7)
                    readonly property bool isLastOfMonth: dayOfMonth + 7 > new Date(root.selected.getFullYear(), root.selected.getMonth() + 1, 0).getDate()
                    readonly property var rule: ({
                        freq: freq,
                        interval: interval,
                        days: freq === "weekly" ? (days.length ? days : [dayCode]) : freq === "monthly" && monthMode !== "day" ? [dayCode] : [],
                        nth: freq === "monthly" ? (monthMode === "last" ? -1 : monthMode === "nth" ? nthOfMonth : 0) : 0,
                        monthDay: 0,
                        until: ends === "until" ? until : null,
                        count: ends === "count" ? count : 0
                    })
                    readonly property string ruleString: GCal.buildRule(rule, allDay)
                    readonly property bool repeatChanged: origCustom ? freq !== "custom" : ruleString !== origRule
                    // Days the repeat falls on, around the month on screen (marked on the month)
                    readonly property var preview: visible && freq !== "none" && freq !== "custom"
                        ? GCal.occurrences(rule, root.selected, new Date(root.shown.getFullYear(), root.shown.getMonth(), -7), new Date(root.shown.getFullYear(), root.shown.getMonth() + 1, 14))
                        : ({})

                    // Where a new event can go: synced calendars, Google (signed in), this computer
                    readonly property var targets: GCal.writableSynced.map(c => ({ id: "vdir:" + c.id, label: c.name, color: c.color || Theme.accent }))
                        .concat(GCal.googleConnected && !GCal.syncReady ? [{ id: "google", label: "Google", color: "#4285f4" }]
                            : !GCal.syncReady && GCal.googleFeed ? [{ id: "google-web", label: "Google", color: "#4285f4" }] : [])
                        .concat([{ id: "local", label: "This computer", color: Theme.accent2 }])
                    function defaultTarget() {
                        const mine = GCal.writableSynced.find(c => c.name.includes("@")) || GCal.writableSynced[0];
                        return mine ? "vdir:" + mine.id : GCal.googleConnected ? "google" : "local";
                    }

                    function setFreq(f) {
                        if (f === freq)
                            return;
                        if (freq !== "none")
                            lastFreq = freq;
                        freq = f;
                        if (f === "weekly" && days.length === 0)
                            days = [dayCode];
                        if (f === "monthly" && monthMode !== "day" && !(monthMode === "last" ? isLastOfMonth : nthOfMonth <= 4))
                            monthMode = "day";
                    }
                    function toggleDay(code) {
                        const has = days.indexOf(code) >= 0;
                        if (has && days.length === 1)
                            return; // at least one day
                        days = has ? days.filter(d => d !== code) : days.concat([code]);
                    }
                    function toggleReminder(m) {
                        reminders = reminders.indexOf(m) >= 0 ? reminders.filter(x => x !== m) : reminders.concat([m]).sort((a, b) => a - b);
                    }
                    function addTag(t) {
                        t = t.replace(/[\s,#]+/g, "");
                        if (t !== "" && !tags.some(x => x.toLowerCase() === t.toLowerCase()))
                            tags = tags.concat([t]);
                        tagInput.text = "";
                    }
                    // All day ⇄ timed: reminders switch to the matching kind
                    onAllDayChanged: {
                        if (root.side === "edit" && reminders.length)
                            reminders = allDay ? (reminders.some(m => m < 0 || m >= 900) ? reminders.filter(m => m < 0 || m >= 900) : [900])
                                : (reminders.some(m => m >= 0 && m < 900) ? reminders.filter(m => m >= 0 && m < 900) : [30]);
                    }
                    function setEnds(e) {
                        ends = e;
                        if (e === "until" && until <= root.selected)
                            until = new Date(root.selected.getFullYear(), root.selected.getMonth() + (freq === "daily" || freq === "weekly" ? 1 : 6), root.selected.getDate());
                        root.pickUntil = e === "until";
                    }

                    function load(e, asNew) {
                        titleField.text = e ? e.title : "";
                        placeField.text = e ? e.location || "" : "";
                        notesField.text = e ? e.description || "" : "";
                        allDay = e ? !!e.allDay : false;
                        if (e && !e.allDay) {
                            const s = GCal.startOf(e), en = GCal.endOf(e);
                            start = s.getHours() * 60 + s.getMinutes();
                            end = Math.min(23 * 60 + 59, Math.max(start + 15, en.getHours() * 60 + en.getMinutes()));
                        } else {
                            const now = new Date();
                            start = root.sameDay(root.selected, now) ? Math.min(22 * 60, Math.ceil((now.getHours() * 60 + now.getMinutes() + 1) / 30) * 30) : 9 * 60;
                            end = start + 60;
                        }
                        importance = e && e.importance ? e.importance : "normal";
                        target = e && !asNew ? e.source : defaultTarget();
                        tags = e ? (e.tags || []).slice() : [];
                        reminders = e ? (e.reminders || []).slice() : [30]; // new events: 30 min before
                        origReminders = asNew ? "" : JSON.stringify(reminders);
                        tagInput.text = "";

                        const r = GCal.parseRule(e ? e.rrule || (e.repeat && e.repeat !== "none" && e.repeat !== "custom" ? "FREQ=" + e.repeat.toUpperCase() : "") : "");
                        recurringSeries = !!e && !asNew && r.freq !== "none";
                        if (e && !asNew)
                            root.goToDay(recurringSeries ? GCal.seriesStartOf(e) : GCal.startOf(e));
                        freq = r.freq;
                        interval = r.interval;
                        days = r.freq === "weekly" ? r.days : [];
                        monthMode = r.nth === -1 ? "last" : r.nth > 0 ? "nth" : "day";
                        ends = r.until ? "until" : r.count ? "count" : "never";
                        until = r.until || new Date(root.selected.getFullYear(), root.selected.getMonth() + 1, root.selected.getDate());
                        count = r.count || 10;
                        origCustom = r.freq === "custom";
                        lastFreq = r.freq !== "none" ? r.freq : "weekly";
                        origRule = asNew ? "" : GCal.buildRule(rule, allDay); // as the editor would write it
                        root.pickUntil = false;
                        focusLater.restart();
                    }
                    Timer { id: focusLater; interval: 80; onTriggered: titleField.focusInput() }

                    function save() {
                        if (titleField.text.trim() === "")
                            return;
                        const fields = {
                            title: titleField.text.trim(),
                            location: placeField.text.trim(),
                            description: notesField.text.trim(),
                            date: GCal.isoDate(root.selected),
                            allDay: allDay,
                            start: root.hhmm(start),
                            end: root.hhmm(end),
                            importance: importance,
                            rrule: canRepeat ? ruleString : "",
                            repeat: canRepeat && freq !== "custom" ? freq : "none",
                            repeatChanged: repeatChanged,
                            tags: tags.concat(tagInput.text.trim() !== "" ? [tagInput.text.trim()] : []),
                            reminders: reminders,
                            remindersChanged: JSON.stringify(reminders) !== origReminders,
                            target: target
                        };
                        if (isNew)
                            GCal.add(fields);
                        else
                            GCal.update(root.editing, fields);
                        root.closeSide();
                    }

                    // ---- Header ----
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        SmallButton { icon: "arrow_back"; onClicked: root.closeSide() }
                        Label { Layout.fillWidth: true; text: editor.isNew ? "New event" : "Edit event"; font.pixelSize: 15; font.weight: Font.Bold }
                        Label { text: "Enter saves · Esc cancels"; font.pixelSize: 10; color: Theme.subtext }
                    }

                    ScrollList {
                        maxHeight: root.bodyHeight - 88
                        Layout.preferredHeight: maxHeight // buttons stay at the bottom
                        spacing: 10

                        // ---- Title + place ----
                        Field {
                            id: titleField
                            big: true
                            placeholder: "Add a title"
                            onAccepted: editor.save()
                        }
                        Field {
                            id: placeField
                            icon: "location_on"
                            placeholder: "Add a place"
                            onAccepted: editor.save()
                        }

                        // ---- When ----
                        Card {
                            ToggleHeader {
                                icon: "event"
                                title: Qt.formatDate(root.selected, "dddd d MMMM yyyy")
                                subtitle: root.pickUntil ? "Now click the end day ←" : editor.recurringSeries ? "First day of the series · pick on the month" : "Pick another day on the month"
                                subtitleColor: root.pickUntil ? Theme.accent2 : Theme.subtext
                                label: "All day"
                                checked: editor.allDay
                                onToggled: editor.allDay = !editor.allDay
                            }
                            RowLayout {
                                visible: !editor.allDay
                                Layout.fillWidth: true
                                spacing: 8
                                Icon { text: "schedule"; size: 17; color: Theme.subtext }
                                TimeBox {
                                    minutes: editor.start
                                    onPicked: m => {
                                        const len = editor.length;
                                        editor.start = Math.max(0, Math.min(23 * 60 + 44, m));
                                        editor.end = Math.min(23 * 60 + 59, editor.start + Math.max(15, len)); // keeps the length
                                    }
                                }
                                Icon { text: "arrow_forward"; size: 14; color: Theme.subtext }
                                TimeBox {
                                    minutes: editor.end
                                    onPicked: m => editor.end = Math.max(editor.start + 15, Math.min(23 * 60 + 59, m))
                                }
                                Item { Layout.fillWidth: true }
                                Label {
                                    text: (editor.length >= 60 ? Math.floor(editor.length / 60) + " h" : "") + (editor.length % 60 ? " " + editor.length % 60 + " min" : "")
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: Theme.subtext
                                }
                            }
                            Flow {
                                visible: !editor.allDay
                                Layout.fillWidth: true
                                Layout.leftMargin: 27
                                spacing: 5
                                Repeater {
                                    model: [{ m: 15, t: "15 min" }, { m: 30, t: "30 min" }, { m: 45, t: "45 min" }, { m: 60, t: "1 h" }, { m: 90, t: "1 h 30" }, { m: 120, t: "2 h" }, { m: 180, t: "3 h" }]
                                    delegate: Pill {
                                        required property var modelData
                                        small: true
                                        text: modelData.t
                                        chosen: editor.length === modelData.m
                                        onClicked: editor.end = Math.min(23 * 60 + 59, editor.start + modelData.m)
                                    }
                                }
                            }
                        }

                        // ---- Repeat ----
                        Card {
                            visible: editor.canRepeat
                            ToggleHeader {
                                icon: "repeat"
                                title: "Repeat"
                                subtitle: editor.freq === "none" ? "Doesn't repeat"
                                    : editor.freq === "custom" ? "Custom repeat from your calendar app · kept as it is"
                                    : GCal.describeRule(editor.rule, root.selected) + (editor.recurringSeries ? "  ·  changes apply to every repeat" : "")
                                subtitleColor: editor.freq === "none" ? Theme.subtext : Theme.accent
                                checked: editor.freq !== "none"
                                onToggled: editor.setFreq(editor.freq === "none" ? editor.lastFreq : "none")
                            }
                            Segmented {
                                visible: editor.freq !== "none"
                                Layout.leftMargin: 27
                                options: [{ id: "daily", label: "Daily" }, { id: "weekly", label: "Weekly" }, { id: "monthly", label: "Monthly" }, { id: "yearly", label: "Yearly" }]
                                    .concat(editor.origCustom ? [{ id: "custom", label: "Custom" }] : [])
                                value: editor.freq
                                onPicked: v => editor.setFreq(v)
                            }

                            ColumnLayout {
                                visible: editor.freq !== "none" && editor.freq !== "custom"
                                Layout.fillWidth: true
                                Layout.leftMargin: 27
                                spacing: 10

                                // Every N …
                                RowLayout {
                                    spacing: 8
                                    Label { text: "Every"; font.pixelSize: 12; Layout.preferredWidth: 44 }
                                    Stepper {
                                        value: editor.interval
                                        from: 1
                                        to: 99
                                        onChangedTo: v => editor.interval = v
                                    }
                                    Label {
                                        readonly property string unit: ({ daily: "day", weekly: "week", monthly: "month", yearly: "year" })[editor.freq] || ""
                                        text: unit + (editor.interval > 1 ? "s" : "")
                                        font.pixelSize: 12
                                    }
                                }

                                // Weekly: which days
                                RowLayout {
                                    visible: editor.freq === "weekly"
                                    spacing: 8
                                    Label { text: "On"; font.pixelSize: 12; Layout.preferredWidth: 44 }
                                    Repeater {
                                        model: GCal.weekOrder
                                        delegate: Rectangle {
                                            id: wd
                                            required property string modelData
                                            readonly property bool on: editor.rule.days.indexOf(modelData) >= 0
                                            implicitWidth: 30
                                            implicitHeight: 30
                                            radius: 15
                                            color: on ? Theme.accent : wdArea.containsMouse ? Theme.hover : "transparent"
                                            border.width: on ? 0 : 1
                                            border.color: Theme.cardBorder
                                            Behavior on color { ColorAnimation { duration: 120 } }
                                            Label {
                                                anchors.centerIn: parent
                                                text: GCal.dayName(wd.modelData).slice(0, 2)
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                                color: wd.on ? Theme.accentText : Theme.text
                                            }
                                            MouseArea { id: wdArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: editor.toggleDay(wd.modelData) }
                                        }
                                    }
                                }

                                // Monthly: on the date or on the weekday
                                RowLayout {
                                    visible: editor.freq === "monthly"
                                    spacing: 8
                                    Label { text: "On"; font.pixelSize: 12; Layout.preferredWidth: 44 }
                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 5
                                        Pill { text: "Day " + editor.dayOfMonth; chosen: editor.monthMode === "day"; onClicked: editor.monthMode = "day" }
                                        Pill {
                                            visible: editor.nthOfMonth <= 4
                                            text: "The " + GCal.nthName(editor.nthOfMonth) + " " + GCal.dayName(editor.dayCode)
                                            chosen: editor.monthMode === "nth"
                                            onClicked: editor.monthMode = "nth"
                                        }
                                        Pill {
                                            visible: editor.isLastOfMonth
                                            text: "The last " + GCal.dayName(editor.dayCode)
                                            chosen: editor.monthMode === "last"
                                            onClicked: editor.monthMode = "last"
                                        }
                                    }
                                }

                                // Ends
                                RowLayout {
                                    spacing: 8
                                    Label { text: "Ends"; font.pixelSize: 12; Layout.preferredWidth: 44 }
                                    Pill { text: "Never"; chosen: editor.ends === "never"; onClicked: editor.setEnds("never") }
                                    Pill {
                                        icon: "event"
                                        text: editor.ends === "until" ? Qt.formatDate(editor.until, "d MMM yyyy") : "On a date"
                                        chosen: editor.ends === "until"
                                        tint: root.pickUntil ? Theme.accent2 : Theme.accent
                                        onClicked: editor.ends === "until" ? root.pickUntil = !root.pickUntil : editor.setEnds("until")
                                    }
                                    Pill { text: "After"; chosen: editor.ends === "count"; onClicked: editor.setEnds("count") }
                                    Stepper {
                                        visible: editor.ends === "count"
                                        value: editor.count
                                        from: 2
                                        to: 999
                                        suffix: " times"
                                        onChangedTo: v => editor.count = v
                                    }
                                }
                                Label {
                                    visible: root.pickUntil
                                    Layout.leftMargin: 52
                                    text: "← click the last day on the month"
                                    font.pixelSize: 10
                                    color: Theme.accent2
                                }
                            }

                        }

                        // ---- Reminders ----
                        Card {
                            ToggleHeader {
                                icon: "notifications"
                                title: "Reminders"
                                subtitle: editor.reminders.length ? GCal.remindersText(editor.reminders, editor.allDay) : "No notification"
                                subtitleColor: editor.reminders.length ? Theme.accent : Theme.subtext
                                checked: editor.reminders.length > 0
                                onToggled: editor.reminders = editor.reminders.length ? [] : [editor.allDay ? 900 : 30]
                            }
                            Flow {
                                visible: editor.reminders.length > 0
                                Layout.fillWidth: true
                                Layout.leftMargin: 27
                                spacing: 5
                                Repeater {
                                    model: editor.allDay ? GCal.allDayReminderChoices : GCal.reminderChoices
                                    delegate: Pill {
                                        required property var modelData
                                        small: true
                                        text: modelData.label
                                        chosen: editor.reminders.indexOf(modelData.m) >= 0
                                        onClicked: editor.toggleReminder(modelData.m)
                                    }
                                }
                            }
                        }

                        // ---- Tags ----
                        Card {
                            ToggleHeader {
                                icon: "sell"
                                title: "Tags"
                                subtitle: editor.tags.length ? editor.tags.length + (editor.tags.length === 1 ? " tag" : " tags") + "  ·  click one in search to see them all" : "Group events and find them in search"
                                subtitleColor: Theme.subtext
                                hasToggle: false
                            }
                            Flow {
                                Layout.fillWidth: true
                                Layout.leftMargin: 27
                                spacing: 5
                                Repeater {
                                    model: editor.tags
                                    delegate: TagChip {
                                        required property string modelData
                                        tag: modelData
                                        removable: true
                                        onRemoved: editor.tags = editor.tags.filter(t => t !== modelData)
                                    }
                                }
                                Rectangle { // type a tag: Enter, space or comma adds it
                                    width: Math.max(110, tagInput.contentWidth + 34)
                                    height: 26
                                    radius: 13
                                    color: "transparent"
                                    border.width: 1
                                    border.color: tagInput.activeFocus ? Qt.alpha(Theme.accent, 0.7) : Theme.cardBorder
                                    Label { x: 10; anchors.verticalCenter: parent.verticalCenter; text: "#"; font.pixelSize: 12; color: Theme.subtext }
                                    TextInput {
                                        id: tagInput
                                        anchors { fill: parent; leftMargin: 22; rightMargin: 10 }
                                        verticalAlignment: TextInput.AlignVCenter
                                        font.family: Theme.font
                                        font.pixelSize: 12
                                        color: Theme.text
                                        clip: true
                                        maximumLength: 30
                                        selectionColor: Qt.alpha(Theme.accent, 0.4)
                                        onAccepted: editor.addTag(text)
                                        onTextEdited: if (/[\s,]$/.test(text)) editor.addTag(text)
                                        Keys.onPressed: event => {
                                            if (event.key === Qt.Key_Backspace && text === "" && editor.tags.length) {
                                                editor.tags = editor.tags.slice(0, -1);
                                                event.accepted = true;
                                            }
                                        }
                                        Keys.onEscapePressed: root.closeSide()
                                        Label {
                                            visible: tagInput.text === "" && !tagInput.activeFocus
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "add tag"
                                            font.pixelSize: 11
                                            color: Theme.subtext
                                        }
                                    }
                                }
                            }
                            Flow { // tags you've used before
                                readonly property var suggestions: GCal.allTags.filter(t => !editor.tags.some(x => x.toLowerCase() === t.name.toLowerCase())
                                    && (tagInput.text === "" || t.name.toLowerCase().startsWith(tagInput.text.toLowerCase()))).slice(0, 10)
                                visible: suggestions.length > 0
                                Layout.fillWidth: true
                                Layout.leftMargin: 27
                                spacing: 5
                                Repeater {
                                    model: parent.suggestions
                                    delegate: TagChip {
                                        required property var modelData
                                        tag: modelData.name
                                        faint: true
                                        onClicked: editor.addTag(modelData.name)
                                    }
                                }
                            }
                        }

                        // ---- Notes ----
                        NotesField { id: notesField }

                        // ---- Color + calendar ----
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Icon { text: "flag"; size: 16; color: Theme.subtext; Layout.rightMargin: 3 }
                            Repeater {
                                model: [{ id: "normal", color: Theme.accent2, label: "Normal" }, { id: "important", color: Theme.yellow, label: "Important" }, { id: "urgent", color: Theme.red, label: "Urgent" }]
                                delegate: Pill {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    dot: modelData.color
                                    tint: modelData.color
                                    text: modelData.label
                                    chosen: editor.importance === modelData.id
                                    onClicked: editor.importance = modelData.id
                                }
                            }
                        }
                        RowLayout {
                            visible: editor.isNew && editor.targets.length > 1
                            Layout.fillWidth: true
                            spacing: 8
                            Icon { text: "calendar_month"; size: 16; color: Theme.subtext; Layout.alignment: Qt.AlignTop; Layout.topMargin: 6 }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 5
                                Repeater {
                                    model: editor.targets
                                    delegate: Pill {
                                        required property var modelData
                                        dot: modelData.color
                                        text: modelData.label
                                        maxTextWidth: 170
                                        chosen: editor.target === modelData.id
                                        onClicked: editor.target = modelData.id
                                    }
                                }
                            }
                        }
                    }

                    // ---- Buttons (always visible) ----
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        DeleteButton {
                            visible: !editor.isNew
                            question: editor.recurringSeries ? "Delete every repeat?" : "Delete?"
                            onConfirmed: GCal.remove(root.editing)
                        }
                        Item { Layout.fillWidth: true }
                        ActButton { text: "Cancel"; onClicked: root.closeSide() }
                        BarButton {
                            implicitHeight: 34
                            implicitWidth: saveRow.implicitWidth + 28
                            radius: 17
                            id: saveButton
                            enabled: titleField.text.trim() !== ""
                            opacity: 1
                            color: enabled ? Theme.accent : Qt.rgba(1, 1, 1, 0.06)
                            hoverColor: Qt.lighter(Theme.accent, 1.12)
                            onClicked: editor.save()
                            RowLayout {
                                id: saveRow
                                spacing: 5
                                Icon { text: editor.target === "google-web" ? "open_in_new" : "check"; size: 16; color: saveButton.enabled ? Theme.accentText : Theme.subtext }
                                Label { text: editor.target === "google-web" ? "Open in Google" : editor.isNew ? "Create" : "Save"; font.pixelSize: 12; font.weight: Font.Bold; color: saveButton.enabled ? Theme.accentText : Theme.subtext }
                            }
                        }
                    }
                    Label { visible: GCal.message !== ""; Layout.fillWidth: true; wrapMode: Text.Wrap; text: GCal.message; color: Theme.red; font.pixelSize: 10 }
                }

                // ===== Calendars =====
                ColumnLayout {
                    visible: root.side === "calendars"
                    Layout.fillWidth: true
                    spacing: 9

                    SideHeader { title: "Your calendars" }

                    // Google (or any CalDAV) kept in sync as folders: editable, offline, every 15 min
                    BarButton {
                        visible: !GCal.syncReady
                        Layout.fillWidth: true
                        implicitHeight: 54
                        radius: 12
                        color: Qt.alpha("#4285f4", 0.14)
                        hoverColor: Qt.alpha("#4285f4", 0.24)
                        border.width: 1
                        border.color: Qt.alpha("#4285f4", 0.5)
                        onClicked: GCal.setupSync()
                        RowLayout {
                            spacing: 10
                            Rectangle {
                                implicitWidth: 28
                                implicitHeight: 28
                                radius: 14
                                color: "white"
                                Label { anchors.centerIn: parent; text: "G"; font.pixelSize: 15; font.weight: Font.Black; color: "#4285f4" }
                            }
                            ColumnLayout {
                                spacing: 0
                                Label { text: "Sync with Google Calendar"; font.pixelSize: 12; font.weight: Font.DemiBold }
                                Label { text: "Sign in once · edit here · works offline"; font.pixelSize: 10; color: Theme.subtext }
                            }
                        }
                    }
                    // Synced account: who · when · Sync now | its calendars | sign in again
                    Card {
                        visible: GCal.syncReady
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            Rectangle {
                                implicitWidth: 32
                                implicitHeight: 32
                                radius: 16
                                color: "white"
                                Label { anchors.centerIn: parent; text: "G"; font.pixelSize: 16; font.weight: Font.Black; color: "#4285f4" }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 1
                                Label {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: (GCal.synced.calendars.find(c => c.name.indexOf("@") > 0) || { name: "Google Calendar" }).name
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                }
                                Label {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: GCal.syncing ? "Syncing…" : GCal.lastSyncText() + "  ·  every 15 min"
                                    font.pixelSize: 11
                                    color: Theme.subtext
                                }
                            }
                            BarButton {
                                implicitHeight: 30
                                implicitWidth: syncRow.implicitWidth + 22
                                radius: 15
                                enabled: !GCal.syncing
                                opacity: 1
                                color: Qt.alpha(Theme.accent, 0.16)
                                hoverColor: Qt.alpha(Theme.accent, 0.28)
                                onClicked: GCal.syncNow()
                                RowLayout {
                                    id: syncRow
                                    spacing: 5
                                    Icon {
                                        text: "sync"
                                        size: 15
                                        color: Theme.accent
                                        RotationAnimation on rotation { running: GCal.syncing; from: 360; to: 0; duration: 1000; loops: Animation.Infinite }
                                    }
                                    Label { text: GCal.syncing ? "Syncing" : "Sync now"; font.pixelSize: 11; font.weight: Font.DemiBold; color: Theme.accent }
                                }
                            }
                        }
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }
                        Repeater {
                            model: GCal.synced.calendars
                            delegate: SourceLine {
                                required property var modelData
                                dot: modelData.color || Theme.accent
                                name: modelData.name
                                detail: modelData.count + (modelData.count === 1 ? " event" : " events")
                                shownOn: modelData.enabled
                                onToggled: GCal.setEnabled(modelData.id, !shownOn)
                            }
                        }
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Label {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                text: GCal.signInExpired ? "Google signed you out" : "Signed in · edits sync both ways"
                                font.pixelSize: 11
                                color: GCal.signInExpired ? Theme.yellow : Theme.subtext
                            }
                            ActButton { icon: "manage_accounts"; text: "Sign in again"; onClicked: GCal.setupSync(true) }
                        }
                    }

                    SourceLine {
                        visible: GCal.googleConnected
                        dot: "#4285f4"
                        name: "Google"
                        detail: "Signed in  ·  add, edit and delete here"
                        shownOn: GCal.sources.google ? GCal.sources.google.enabled : true
                        removable: true
                        onToggled: GCal.setEnabled("google", !shownOn)
                        onRemoved: GCal.signOutGoogle()
                    }
                    Label {
                        visible: !GCal.syncReady
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: "Notion Calendar uses your Google account, so its events show up too."
                        font.pixelSize: 10
                        color: Theme.subtext
                    }

                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border }

                    SourceLine {
                        dot: Theme.accent2
                        name: "This computer"
                        detail: GCal.sources.local ? GCal.sources.local.count + (GCal.sources.local.count === 1 ? " event" : " events") : ""
                        shownOn: GCal.sources.local ? GCal.sources.local.enabled : true
                        onToggled: GCal.setEnabled("local", !shownOn)
                    }
                    Repeater {
                        model: GCal.sources.subscriptions || []
                        delegate: SourceLine {
                            required property var modelData
                            dot: modelData.color || Theme.accent
                            name: modelData.name
                            detail: "By link  ·  read-only"
                            shownOn: modelData.enabled
                            removable: true
                            onToggled: GCal.setEnabled(modelData.id, !shownOn)
                            onRemoved: GCal.unsubscribe(modelData.id)
                        }
                    }

                    Label { text: "Add by link  ·  iCloud, Proton, holidays…"; font.pixelSize: 11; font.weight: Font.DemiBold; color: Theme.subtext; Layout.topMargin: 2 }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Field {
                            id: linkField
                            placeholder: "https://… or webcal://…"
                            onAccepted: root.addLink()
                        }
                        BarButton {
                            implicitHeight: 34
                            implicitWidth: 52
                            radius: 10
                            id: addButton
                            enabled: linkField.text.trim() !== "" && !GCal.busy
                            opacity: 1
                            color: enabled ? Theme.accent : Qt.rgba(1, 1, 1, 0.06)
                            hoverColor: Qt.lighter(Theme.accent, 1.12)
                            onClicked: root.addLink()
                            Label { text: GCal.busy ? "…" : "Add"; font.pixelSize: 12; font.weight: Font.DemiBold; color: addButton.enabled ? Theme.accentText : Theme.subtext }
                        }
                    }
                    Label { visible: GCal.message !== ""; Layout.fillWidth: true; wrapMode: Text.Wrap; text: GCal.message; color: Theme.red; font.pixelSize: 10 }
                }
            }
        }
    }

    function addLink() {
        const url = linkField.text.trim();
        if (url === "" || GCal.busy)
            return;
        GCal.subscribe(url, good => {
            if (good)
                linkField.text = "";
        });
    }

    // ================= Pieces =================

    // Agenda row: time · color · title · place, 26 px. Click = details (edit / duplicate / delete),
    // right click = edit
    component AgendaLine: Rectangle {
        id: al
        property var event: null
        property bool showDate: false // search results: "Fri 3 Oct" before the time
        Layout.fillWidth: true
        implicitHeight: 28
        radius: 8
        color: alArea.containsMouse ? Theme.hover : "transparent"
        MouseArea {
            id: alArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton && GCal.canEdit(al.event))
                    root.editEvent(al.event);
                else
                    root.openEvent(al.event);
            }
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
            spacing: 8
            Label {
                visible: al.showDate
                Layout.preferredWidth: 92
                text: al.event ? Qt.formatDate(GCal.startOf(al.event), GCal.startOf(al.event).getFullYear() === new Date().getFullYear() ? "ddd d MMM" : "d MMM yyyy") : ""
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
            Label {
                Layout.preferredWidth: 88
                text: al.event ? (al.event.allDay ? "all day" : GCal.timeRange(al.event)) : ""
                font.pixelSize: 11
                font.features: { "tnum": 1 }
                color: Theme.subtext
            }
            Rectangle { implicitWidth: 3; implicitHeight: 14; radius: 1.5; color: al.event ? GCal.colorOf(al.event) : "transparent" }
            Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 60
                elide: Text.ElideRight
                text: al.event ? al.event.title : ""
                font.pixelSize: 12
            }
            Repeater {
                model: al.event ? (al.event.tags || []).slice(0, 2) : []
                delegate: Label {
                    required property string modelData
                    text: "#" + modelData
                    font.pixelSize: 10
                    color: GCal.tagColor(modelData)
                }
            }
            Label {
                visible: al.event !== null && !!al.event.location && !al.showDate
                Layout.maximumWidth: 120
                elide: Text.ElideRight
                text: al.event && al.event.location ? al.event.location : ""
                font.pixelSize: 11
                color: Theme.subtext
            }
            Icon { visible: al.event !== null && (!!al.event.rrule || (!!al.event.repeat && al.event.repeat !== "none")); text: "repeat"; size: 11; color: Theme.subtext }
        }
    }

    // One event in a list: one line (color · title · time). Click = details, right click = edit
    component EventLine: Rectangle {
        id: el
        property var event: null
        Layout.fillWidth: true
        implicitHeight: 30
        radius: 8
        color: elArea.containsMouse ? Theme.hover : root.side === "details" && root.viewing === event ? Qt.alpha(Theme.accent, 0.14) : "transparent"
        MouseArea {
            id: elArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton && GCal.canEdit(el.event))
                    root.editEvent(el.event);
                else
                    root.openEvent(el.event);
            }
        }
        RowLayout {
            anchors { fill: parent; leftMargin: 6; rightMargin: 8 }
            spacing: 8
            Rectangle { implicitWidth: 3; implicitHeight: 16; radius: 1.5; color: el.event ? GCal.colorOf(el.event) : "transparent" }
            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: el.event ? el.event.title : ""; font.pixelSize: 12 }
            Icon { visible: el.event !== null && !!el.event.repeat && el.event.repeat !== "none"; text: "repeat"; size: 12; color: Theme.subtext }
            Label {
                text: el.event ? (el.event.allDay ? "all day" : Qt.formatTime(GCal.startOf(el.event), "HH:mm")) : ""
                font.pixelSize: 11
                color: Theme.subtext
            }
        }
    }

    // A list that scrolls once it's taller than maxHeight
    component ScrollList: Flickable {
        id: sl
        property int maxHeight: 200
        default property alias items: slCol.data
        property alias spacing: slCol.spacing
        readonly property bool overflow: slCol.implicitHeight > height + 1
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(slCol.implicitHeight, maxHeight)
        contentHeight: slCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: sl.overflow ? QQC.ScrollBar.AsNeeded : QQC.ScrollBar.AlwaysOff }
        ColumnLayout {
            id: slCol
            width: sl.width - (sl.overflow ? 10 : 0)
            spacing: 1
        }
    }

    // Header of the right side, with a back arrow
    component SideHeader: RowLayout {
        id: sh
        property string title
        Layout.fillWidth: true
        spacing: 6
        SmallButton { icon: "arrow_back"; onClicked: root.closeSide() }
        Label { Layout.fillWidth: true; text: sh.title; font.pixelSize: 15; font.weight: Font.Bold }
    }

    // A view tab in the header: big text, the chosen one bright
    component ViewTab: MouseArea {
        id: vt
        property string text
        property string extra: ""
        property bool chosen: false
        readonly property real labelWidth: vtRow.implicitWidth
        implicitWidth: vtRow.implicitWidth
        implicitHeight: vtRow.implicitHeight
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Row {
            id: vtRow
            spacing: 6
            Label {
                text: vt.text
                font.pixelSize: 22
                font.weight: Font.Bold
                color: vt.chosen ? Theme.text : vt.containsMouse ? Qt.alpha(Theme.text, 0.75) : Theme.subtext
                Behavior on color { ColorAnimation { duration: 150 } }
            }
            Label {
                visible: vt.extra !== ""
                anchors.baseline: parent.children[0].baseline
                text: vt.extra
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: vt.chosen ? Theme.accent : Theme.subtext
            }
        }
    }

    // Round icon button in the header (36 px, like the other header controls)
    component IconAction: BarButton {
        id: ia
        property string icon
        property bool chosen: false
        property bool spinning: false
        implicitWidth: 38
        implicitHeight: 38
        radius: 19
        color: chosen ? Qt.alpha(Theme.accent, 0.16) : Theme.card
        hoverColor: Theme.hover
        border.width: 1
        border.color: chosen ? Qt.alpha(Theme.accent, 0.6) : Theme.cardBorder
        Icon {
            text: ia.icon
            size: 18
            color: ia.chosen ? Theme.accent : Theme.text
            RotationAnimation on rotation { running: ia.spinning; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
        }
    }

    // One side of the Calendar | Weather switch
    component TabButton: MouseArea {
        id: tb2
        property string icon
        property string text
        property bool chosen: false
        property color iconColor: Theme.subtext
        implicitWidth: tbRow2.implicitWidth + 28
        height: parent ? parent.height : 30
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Rectangle { // hover on the side that isn't chosen
            anchors.fill: parent
            radius: height / 2
            color: !tb2.chosen && tb2.containsMouse ? Theme.hover : "transparent"
        }
        RowLayout {
            id: tbRow2
            anchors.centerIn: parent
            spacing: 6
            Icon { text: tb2.icon; size: 16; fill: true; color: tb2.chosen && tb2.icon === "calendar_month" ? Theme.accent : tb2.iconColor }
            Label { text: tb2.text; font.pixelSize: 12; font.weight: tb2.chosen ? Font.Bold : Font.DemiBold; color: tb2.chosen ? Theme.accent : Theme.subtext }
        }
    }

    // Header buttons (New, weather, calendars)
    component HeadButton: BarButton {
        id: hb
        property string icon
        property string label: ""
        property bool accent: false
        property bool selectedLook: false
        property color iconColor: Theme.subtext
        implicitHeight: 32
        implicitWidth: hb.label === "" ? 32 : hbRow.implicitWidth + 22
        radius: 16
        color: hb.accent ? Theme.accent : hb.selectedLook ? Qt.alpha(Theme.accent, 0.18) : Qt.rgba(1, 1, 1, 0.06)
        hoverColor: hb.accent ? Theme.accent : Theme.hover
        RowLayout {
            id: hbRow
            spacing: 5
            Icon { text: hb.icon; size: 16; color: hb.accent ? Theme.accentText : hb.selectedLook ? Theme.accent : hb.iconColor }
            Label { visible: hb.label !== ""; text: hb.label; font.pixelSize: 11; font.weight: Font.DemiBold; color: hb.accent ? Theme.accentText : Theme.text }
        }
    }

    component SmallButton: BarButton {
        id: sb
        property string icon: ""
        property string text: ""
        implicitHeight: 26
        implicitWidth: sb.text === "" ? 26 : sbLabel.implicitWidth + 16
        radius: 13
        Icon { visible: sb.icon !== ""; text: sb.icon; size: 17; color: Theme.text }
        Label { id: sbLabel; visible: sb.text !== ""; text: sb.text; font.pixelSize: 10; color: Theme.accent }
    }

    component ActButton: BarButton {
        id: ab
        property string icon: ""
        property string text: ""
        implicitHeight: 32
        implicitWidth: abRow.implicitWidth + 22
        radius: 16
        color: Qt.rgba(1, 1, 1, 0.07)
        RowLayout {
            id: abRow
            spacing: 5
            Icon { visible: ab.icon !== ""; text: ab.icon; size: 15; color: Theme.text }
            Label { visible: ab.text !== ""; text: ab.text; font.pixelSize: 11; color: Theme.text }
        }
    }

    // Trash button; the first click asks "Delete?", the second deletes
    component DeleteButton: BarButton {
        id: db
        property string question: "Delete?"
        signal confirmed
        implicitHeight: 32
        implicitWidth: dbRow.implicitWidth + 22
        radius: 16
        color: root.confirmDelete ? Qt.alpha(Theme.red, 0.25) : Qt.rgba(1, 1, 1, 0.07)
        hoverColor: Qt.alpha(Theme.red, 0.2)
        onClicked: {
            if (root.confirmDelete) {
                db.confirmed();
                root.closeSide();
            } else {
                root.confirmDelete = true;
            }
        }
        RowLayout {
            id: dbRow
            spacing: 5
            Icon { text: "delete"; size: 15; color: Theme.red }
            Label { visible: root.confirmDelete; text: db.question; font.pixelSize: 11; font.weight: Font.DemiBold; color: Theme.red }
        }
    }

    // Card heading: icon · title + one-line description · (label) switch on the right
    component ToggleHeader: RowLayout {
        id: th
        property string icon
        property string title
        property string subtitle
        property color subtitleColor: Theme.subtext
        property string label: ""
        property bool checked: false
        property bool hasToggle: true
        signal toggled
        Layout.fillWidth: true
        spacing: 10
        Icon { Layout.alignment: Qt.AlignTop; Layout.topMargin: 1; text: th.icon; size: 17; color: th.checked || !th.hasToggle || th.icon === "event" ? Theme.accent : Theme.subtext }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: th.title; font.pixelSize: 13; font.weight: Font.DemiBold }
            Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: th.subtitle; font.pixelSize: 11; color: th.subtitleColor }
        }
        Label { visible: th.label !== ""; Layout.alignment: Qt.AlignTop; Layout.topMargin: 3; text: th.label; font.pixelSize: 12; color: Theme.subtext }
        Toggle { visible: th.hasToggle; Layout.alignment: Qt.AlignTop; checked: th.checked; onToggled: th.toggled() }
    }

    // #tag chip (its own color); removable in the editor, faint = a suggestion
    component TagChip: Rectangle {
        id: tc
        property string tag
        property int count: 0
        property bool chosen: false
        property bool removable: false
        property bool faint: false
        readonly property color tint: GCal.tagColor(tag)
        signal clicked
        signal removed
        implicitWidth: tcRow.implicitWidth + 16
        implicitHeight: 26
        radius: 13
        color: chosen ? Qt.alpha(tint, 0.3) : faint ? (tcArea.containsMouse ? Qt.alpha(tint, 0.12) : "transparent") : Qt.alpha(tint, tcArea.containsMouse ? 0.24 : 0.15)
        border.width: 1
        border.color: chosen ? Qt.alpha(tint, 0.8) : faint ? Qt.alpha(tint, 0.3) : "transparent"
        MouseArea { id: tcArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tc.clicked() }
        RowLayout {
            id: tcRow
            anchors.centerIn: parent
            spacing: 4
            Label { text: (tc.faint ? "+ #" : "#") + tc.tag; font.pixelSize: 11; font.weight: Font.DemiBold; color: tc.tint; opacity: tc.faint ? 0.8 : 1 }
            Label { visible: tc.count > 0; text: tc.count; font.pixelSize: 10; color: Theme.subtext }
            Icon {
                visible: tc.removable
                text: "close"
                size: 13
                color: tc.tint
                MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: tc.removed() }
            }
        }
    }

    // Icon + text line in the event details
    component DetailRow: RowLayout {
        id: dr
        property string icon
        property string text
        property color dot: "transparent"
        property int maxLines: 2
        property bool dimmed: false
        Layout.fillWidth: true
        spacing: 10
        Icon { Layout.alignment: Qt.AlignTop; text: dr.icon; size: 17; color: Theme.subtext }
        Rectangle { visible: dr.dot.a > 0; Layout.alignment: Qt.AlignVCenter; implicitWidth: 9; implicitHeight: 9; radius: 4.5; color: dr.dot }
        Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            maximumLineCount: dr.maxLines
            elide: Text.ElideRight
            text: dr.text
            font.pixelSize: 13
            color: dr.dimmed ? Theme.subtext : Theme.text
            textFormat: Text.PlainText
        }
    }

    component Tag: Rectangle {
        id: tag
        property string icon
        property string text
        implicitWidth: tagRow.implicitWidth + 14
        implicitHeight: 22
        radius: 11
        color: Qt.rgba(1, 1, 1, 0.07)
        RowLayout {
            id: tagRow
            anchors.centerIn: parent
            spacing: 4
            Icon { text: tag.icon; size: 12; color: Theme.subtext }
            Label { text: tag.text; font.pixelSize: 10 }
        }
    }

    // One calendar: color · name · detail · show/hide · remove
    component SourceLine: RowLayout {
        id: src
        property color dot: Theme.accent
        property string name
        property string detail
        property bool shownOn: true
        property bool removable: false
        signal toggled
        signal removed
        Layout.fillWidth: true
        spacing: 9
        Rectangle { implicitWidth: 10; implicitHeight: 10; radius: 5; color: src.dot; opacity: src.shownOn ? 1 : 0.35 }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 0
            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: src.name; font.pixelSize: 13; opacity: src.shownOn ? 1 : 0.5 }
            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: src.detail; font.pixelSize: 10; color: Theme.subtext }
        }
        Toggle { checked: src.shownOn; onToggled: src.toggled() }
        SmallButton { visible: src.removable; icon: "close"; onClicked: src.removed() }
    }

    // Time: type it (0–23 : 0–59), scroll the hours (±1 h) or minutes (±5 min), or pick from the list (▾)
    component TimeBox: Rectangle {
        id: tb
        property int minutes: 0
        signal picked(int m)
        implicitWidth: tbRow.implicitWidth + 12
        implicitHeight: 34
        radius: 10
        color: Theme.card
        border.width: 1
        border.color: hIn.activeFocus || mIn.activeFocus || list.opened ? Qt.alpha(Theme.accent, 0.7) : Theme.cardBorder

        function sync() {
            if (!hIn.activeFocus)
                hIn.text = String(Math.floor(minutes / 60)).padStart(2, "0");
            if (!mIn.activeFocus)
                mIn.text = String(minutes % 60).padStart(2, "0");
        }
        function commit() {
            const h = Math.max(0, Math.min(23, parseInt(hIn.text || "0")));
            const m = Math.max(0, Math.min(59, parseInt(mIn.text || "0")));
            tb.picked(h * 60 + m);
            sync();
        }
        function nudge(delta, snap) {
            let m = tb.minutes + delta;
            if (snap)
                m = Math.round(m / snap) * snap;
            tb.picked(Math.max(0, Math.min(23 * 60 + 59, m)));
        }
        onMinutesChanged: sync()
        Component.onCompleted: sync()

        RowLayout {
            id: tbRow
            anchors.verticalCenter: parent.verticalCenter
            x: 8
            spacing: 0
            Rectangle { // hours: scroll = ±1 h
                implicitWidth: 28
                implicitHeight: 26
                radius: 7
                color: hHover.hovered ? Theme.hover : "transparent"
                HoverHandler { id: hHover }
                WheelHandler { onWheel: event => tb.nudge(event.angleDelta.y > 0 ? 60 : -60, 0) }
                TextInput {
                    id: hIn
                    anchors.fill: parent
                    horizontalAlignment: TextInput.AlignHCenter
                    verticalAlignment: TextInput.AlignVCenter
                    maximumLength: 2
                    validator: IntValidator { bottom: 0; top: 23 }
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    color: Theme.text
                    selectByMouse: true
                    selectionColor: Qt.alpha(Theme.accent, 0.4)
                    onActiveFocusChanged: activeFocus ? selectAll() : tb.commit()
                    onAccepted: tb.commit()
                    onTextEdited: if (text.length === 2) mIn.forceActiveFocus()
                    Keys.onUpPressed: tb.nudge(60, 0)
                    Keys.onDownPressed: tb.nudge(-60, 0)
                    KeyNavigation.tab: mIn
                }
            }
            Label { text: ":"; font.pixelSize: 15; font.weight: Font.Bold; color: Theme.subtext }
            Rectangle { // minutes: scroll = ±5 min
                implicitWidth: 28
                implicitHeight: 26
                radius: 7
                color: mHover.hovered ? Theme.hover : "transparent"
                HoverHandler { id: mHover }
                WheelHandler { onWheel: event => tb.nudge(event.angleDelta.y > 0 ? 5 : -5, 5) }
                TextInput {
                    id: mIn
                    anchors.fill: parent
                    horizontalAlignment: TextInput.AlignHCenter
                    verticalAlignment: TextInput.AlignVCenter
                    maximumLength: 2
                    validator: IntValidator { bottom: 0; top: 59 }
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    color: Theme.text
                    selectByMouse: true
                    selectionColor: Qt.alpha(Theme.accent, 0.4)
                    onActiveFocusChanged: activeFocus ? selectAll() : tb.commit()
                    onAccepted: tb.commit()
                    Keys.onUpPressed: tb.nudge(5, 5)
                    Keys.onDownPressed: tb.nudge(-5, 5)
                }
            }
            BarButton { // ▾ list of times
                implicitWidth: 22
                implicitHeight: 26
                radius: 7
                onClicked: list.opened ? list.close() : list.open()
                Icon { text: list.opened ? "expand_less" : "expand_more"; size: 16; color: Theme.subtext }
            }
        }

        QQC.Popup {
            id: list
            y: tb.height + 4
            width: 104
            height: 232
            padding: 4
            onOpened: times.positionViewAtIndex(Math.round(tb.minutes / 15), ListView.Center)
            background: Rectangle {
                radius: 12
                color: Qt.rgba(0.09, 0.09, 0.13, 0.98)
                border.width: 1
                border.color: Qt.alpha(Theme.accent, 0.3)
            }
            contentItem: ListView {
                id: times
                clip: true
                model: 96 // every 15 minutes
                boundsBehavior: Flickable.StopAtBounds
                QQC.ScrollBar.vertical: QQC.ScrollBar { width: 4 }
                delegate: Rectangle {
                    id: slot
                    required property int index
                    readonly property bool current: tb.minutes === index * 15
                    width: times.width - 6
                    height: 28
                    radius: 8
                    color: current ? Theme.accent : slotArea.containsMouse ? Theme.hover : "transparent"
                    Label {
                        anchors.centerIn: parent
                        text: root.hhmm(slot.index * 15)
                        font.pixelSize: 12
                        font.weight: slot.current ? Font.Bold : Font.Normal
                        color: slot.current ? Theme.accentText : slot.index % 4 === 0 ? Theme.text : Theme.subtext
                    }
                    MouseArea {
                        id: slotArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            tb.picked(slot.index * 15);
                            list.close();
                        }
                    }
                }
            }
        }
    }

    // Segmented switch with a sliding highlight
    component Segmented: Rectangle {
        id: seg
        property var options: []
        property string value: ""
        signal picked(string v)
        readonly property int current: Math.max(0, options.findIndex(o => o.id === value))
        readonly property real slot: (width - 4) / Math.max(1, options.length)
        Layout.fillWidth: true
        implicitHeight: 28
        radius: 14
        color: Theme.card
        border.color: Theme.cardBorder
        border.width: 1
        Rectangle {
            x: 2 + seg.current * seg.slot
            y: 2
            width: seg.slot
            height: seg.height - 4
            radius: height / 2
            color: Theme.accent
            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
        Row {
            anchors.fill: parent
            anchors.margins: 2
            Repeater {
                model: seg.options
                delegate: MouseArea {
                    id: so
                    required property var modelData
                    required property int index
                    width: seg.slot
                    height: parent.height
                    cursorShape: Qt.PointingHandCursor
                    onClicked: seg.picked(so.modelData.id)
                    Label {
                        anchors.centerIn: parent
                        text: so.modelData.label
                        font.pixelSize: 10
                        font.weight: seg.current === so.index ? Font.Bold : Font.Normal
                        color: seg.current === so.index ? Theme.accentText : Theme.text
                    }
                }
            }
        }
    }

    // Single-line text input
    component Field: Rectangle {
        id: fieldBox
        property alias text: input.text
        property string placeholder
        property string icon: ""
        property bool big: false
        signal accepted
        function focusInput() {
            input.forceActiveFocus();
        }
        Layout.fillWidth: true
        implicitHeight: big ? 44 : 36
        radius: big ? 12 : 10
        color: Theme.card
        border.color: input.activeFocus ? Qt.alpha(Theme.accent, 0.7) : Theme.cardBorder
        border.width: 1
        Icon {
            visible: fieldBox.icon !== ""
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: fieldBox.icon
            size: 16
            color: input.activeFocus ? Theme.accent : Theme.subtext
        }
        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: fieldBox.icon !== "" ? 34 : 12
            anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            font.family: Theme.font
            font.pixelSize: fieldBox.big ? 16 : 12
            font.weight: fieldBox.big ? Font.DemiBold : Font.Normal
            color: Theme.text
            clip: true
            selectByMouse: true
            selectionColor: Qt.alpha(Theme.accent, 0.4)
            onAccepted: fieldBox.accepted()
            Keys.onEscapePressed: root.closeSide()
            Label {
                visible: input.text === ""
                text: fieldBox.placeholder
                color: Theme.subtext
                font.pixelSize: input.font.pixelSize
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    // Multi-line notes (grows up to a few lines, then scrolls)
    component NotesField: Rectangle {
        id: nf
        property alias text: notesEdit.text
        Layout.fillWidth: true
        implicitHeight: Math.min(120, Math.max(60, notesEdit.contentHeight + 20))
        radius: 10
        color: Theme.card
        border.width: 1
        border.color: notesEdit.activeFocus ? Qt.alpha(Theme.accent, 0.7) : Theme.cardBorder
        Icon {
            x: 10
            y: 10
            text: "notes"
            size: 16
            color: notesEdit.activeFocus ? Theme.accent : Theme.subtext
        }
        Flickable {
            id: nfFlick
            anchors { fill: parent; leftMargin: 34; rightMargin: 10; topMargin: 10; bottomMargin: 10 }
            contentHeight: notesEdit.contentHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: notesEdit
                width: nfFlick.width
                wrapMode: TextEdit.Wrap
                font.family: Theme.font
                font.pixelSize: 12
                color: Theme.text
                selectByMouse: true
                selectionColor: Qt.alpha(Theme.accent, 0.4)
                Keys.onEscapePressed: root.closeSide()
                onCursorRectangleChanged: {
                    if (cursorRectangle.y + cursorRectangle.height > nfFlick.contentY + nfFlick.height)
                        nfFlick.contentY = cursorRectangle.y + cursorRectangle.height - nfFlick.height;
                    else if (cursorRectangle.y < nfFlick.contentY)
                        nfFlick.contentY = cursorRectangle.y;
                }
            }
            Label {
                visible: notesEdit.text === ""
                text: "Add notes, links, details…"
                color: Theme.subtext
                font.pixelSize: 12
            }
        }
    }

    // Rounded group of settings
    component Card: Rectangle {
        default property alias body: cardCol.data
        Layout.fillWidth: true
        implicitHeight: cardCol.implicitHeight + 24
        radius: Theme.cardRadius
        color: Theme.card
        border.width: 1
        border.color: Theme.cardBorder
        ColumnLayout {
            id: cardCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 10
        }
    }

    // Choice button (repeat options, colors, calendars, lengths)
    component Pill: Rectangle {
        id: pl
        property string text
        property string icon: ""
        property color dot: "transparent"
        property color tint: Theme.accent
        property bool chosen: false
        property bool small: false
        property int maxTextWidth: 400
        signal clicked
        implicitWidth: plRow.implicitWidth + (small ? 16 : 22)
        implicitHeight: small ? 26 : 30
        radius: height / 2
        color: chosen ? Qt.alpha(tint, 0.2) : plArea.containsMouse ? Theme.hover : "transparent"
        border.width: 1
        border.color: chosen ? Qt.alpha(tint, 0.75) : Theme.cardBorder
        Behavior on color { ColorAnimation { duration: 120 } }
        RowLayout {
            id: plRow
            anchors.centerIn: parent
            spacing: 5
            Rectangle { visible: pl.dot.a > 0; implicitWidth: 8; implicitHeight: 8; radius: 4; color: pl.dot }
            Icon { visible: pl.icon !== ""; text: pl.icon; size: 14; color: pl.chosen ? pl.tint : Theme.subtext }
            Label {
                Layout.maximumWidth: pl.maxTextWidth
                elide: Text.ElideRight
                text: pl.text
                font.pixelSize: pl.small ? 11 : 12
                font.weight: pl.chosen ? Font.DemiBold : Font.Normal
                color: pl.chosen ? pl.tint : Theme.text
            }
        }
        MouseArea { id: plArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pl.clicked() }
    }

    // − N +  (scroll works too)
    component Stepper: Rectangle {
        id: st
        property int value: 1
        property int from: 1
        property int to: 99
        property string suffix: ""
        signal changedTo(int v)
        implicitWidth: stRow.implicitWidth + 6
        implicitHeight: 30
        radius: 15
        color: Theme.card
        border.width: 1
        border.color: Theme.cardBorder
        WheelHandler { onWheel: event => st.changedTo(Math.max(st.from, Math.min(st.to, st.value + (event.angleDelta.y > 0 ? 1 : -1)))) }
        RowLayout {
            id: stRow
            anchors.centerIn: parent
            spacing: 2
            SmallButton { icon: "remove"; enabled: st.value > st.from; onClicked: st.changedTo(st.value - 1) }
            Label {
                Layout.minimumWidth: 22
                horizontalAlignment: Text.AlignHCenter
                text: st.value + st.suffix
                font.pixelSize: 12
                font.weight: Font.Bold
            }
            SmallButton { icon: "add"; enabled: st.value < st.to; onClicked: st.changedTo(st.value + 1) }
        }
    }
}
