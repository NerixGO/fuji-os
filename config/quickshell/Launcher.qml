import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

// Fuji menu (tap Super, Super+R or the bar's Fuji button).
// Left: you, the time, what's playing, recent apps, quick actions and power.
// Right: search, category pills and the apps; right click an app to edit / move / remove it.
Scope {
    id: root

    property bool open: false
    property string query: ""
    property string category: Apps.favorites.length > 0 ? "Favorites" : "All"
    property var menuEntry: null // app whose right-click menu is open
    property bool menuMoving: false // right-click menu shows the category list
    property var editorEntry: undefined // undefined = editor closed, null = new app, entry = edit
    property var menuPkg: null          // how the right-clicked app was installed (for Uninstall)
    property bool confirmUninstall: false
    property string powerHint: ""       // name of the hovered power button

    readonly property bool storeMode: category === "Store"
    property var storeResults: []

    readonly property var sidebar: {
        const items = [
            { id: "Favorites", label: "Favorites", icon: "star" },
            { id: "All", label: "All", icon: "apps" }
        ];
        if (Apps.recentEntries.length > 0)
            items.splice(1, 0, { id: "Recent", label: "Recent", icon: "history" });
        for (const c of Apps.categories)
            if (Apps.inCategory(c.id).length > 0)
                items.push(c);
        items.push({ id: "Store", label: "Install apps", icon: "storefront" });
        return items;
    }

    readonly property var shown: storeMode ? [] : query.trim() !== "" ? Apps.search(query) : category === "Recent" ? Apps.recentEntries : Apps.inCategory(category)

    // Store search runs a moment after typing stops (~74k packages)
    Timer {
        id: storeSearch
        interval: 180
        onTriggered: root.storeResults = Store.search(root.query, 80)
    }
    onQueryChanged: if (storeMode) storeSearch.restart()
    onStoreModeChanged: {
        if (storeMode) {
            Store.ensureLoaded();
            storeSearch.restart();
        }
    }
    Connections {
        target: Store
        function onLoadedChanged() {
            if (root.storeMode)
                storeSearch.restart();
        }
    }

    function toggle() {
        open = !open;
    }

    function launch(entry) {
        if (!entry)
            return;
        open = false;
        Apps.launch(entry);
    }

    function run(cmd) {
        open = false;
        Quickshell.execDetached(cmd);
    }

    onMenuEntryChanged: {
        menuMoving = false;
        confirmUninstall = false;
        menuPkg = null;
        const entry = menuEntry;
        if (entry)
            Apps.packageInfo(entry, info => {
                if (root.menuEntry === entry)
                    root.menuPkg = info;
            });
    }

    function openEditor(entry) {
        menuEntry = null;
        editorEntry = entry;
        edName.text = entry ? entry.name : "";
        edExec.text = entry ? entry.execString : "";
        edIcon.text = entry ? entry.icon : "";
        editorCategory = entry ? Apps.categoryOf(entry) : (category === "Favorites" || category === "All" ? "Other" : category);
        edName.forceActiveFocus();
    }

    property string editorCategory: "Other"

    // 0 → 1 while opening, started once the window exists (started together, the first frames went
    // into creating the window and the opening looked like a stutter); back to 0 when closing
    property real shown_: 0
    NumberAnimation { id: showAnim; target: root; property: "shown_"; to: 1; duration: 130; easing.type: Easing.OutCubic }
    NumberAnimation { id: hideAnim; target: root; property: "shown_"; to: 0; duration: 90; easing.type: Easing.InCubic }

    onOpenChanged: {
        ShellState.refreshPointer();
        if (open) {
            hideAnim.stop();
            Qt.callLater(() => { if (root.open) showAnim.restart(); });
        } else {
            showAnim.stop();
            hideAnim.restart();
        }
        if (open) {
            query = "";
            search.text = "";
            menuEntry = null;
            editorEntry = undefined;
            powerHint = "";
            category = Apps.favorites.length > 0 ? "Favorites" : "All";
            grid.currentIndex = 0;
        }
    }

    GlobalShortcut {
        name: "launcher"
        description: "Open the Fuji menu"
        onPressed: root.toggle()
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void {
            root.toggle();
        }
        // Open straight into "Install apps" with a search, e.g. `qs ipc call launcher store obs`
        function store(query: string): void {
            root.open = true;
            root.category = "Store";
            search.text = query;
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    readonly property string greeting: {
        const h = clock.date.getHours();
        return h < 5 ? "Good night" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening";
    }
    readonly property var nowPlayer: Players.current
    readonly property string userName: {
        const u = Quickshell.env("USER") || "";
        return u.charAt(0).toUpperCase() + u.slice(1);
    }

    PanelWindow {
        id: window
        GrabWhileOpen { on: root.open; windows: [window]; onOutsideClick: root.open = false }

        visible: root.open || root.shown_ > 0
        screen: {
            const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
            for (let i = 0; i < Quickshell.screens.length; i++)
                if (Quickshell.screens[i].name === name)
                    return Quickshell.screens[i];
            return null;
        }
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "launcher"
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        onVisibleChanged: if (visible) search.forceActiveFocus()

        // Dimmed backdrop; click closes
        Rectangle {
            anchors.fill: parent
            // Just under the blur threshold (layer rule ignore_alpha 0.5): only the card gets blurred,
            // not the whole screen on every frame
            color: "#70000000"
            opacity: root.shown_

            MouseArea {
                anchors.fill: parent
                onClicked: root.open = false
            }
        }

        Rectangle {
            id: card

            anchors.horizontalCenter: parent.horizontalCenter
            y: (parent.height - height) / 2
            width: Math.min(1040, window.width - 80)
            height: Math.min(700, window.height - 100)
            radius: 28
            // Readable over anything, even with very see-through panels
            color: Qt.rgba(0.085, 0.085, 0.13, Math.max(0.92, Settings.theme.panelOpacity))
            border.color: Theme.border
            border.width: 1
            scale: 0.97 + 0.03 * root.shown_
            opacity: root.shown_
            // while it moves: drawn as one picture (cheap); sharp again once it's still
            layer.enabled: root.shown_ > 0 && root.shown_ < 1
            layer.smooth: true

            // A soft glow of the theme's accents in the top-left corner
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.10) }
                    GradientStop { position: 0.45; color: "transparent" }
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.menuEntry = null
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 16

                // ================= Left: you, now, recent, quick actions, power =================
                ClippingRectangle {
                    Layout.fillHeight: true
                    Layout.fillWidth: false
                    Layout.preferredWidth: 280
                    radius: 22
                    color: "#0cffffff"
                    border.color: Theme.border
                    border.width: 1

                    // A soft glow of the theme colors behind the greeting and the clock
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        height: heroEnd.y + heroEnd.height + 18 + 18
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.20) }
                            GradientStop { position: 0.6; color: Qt.alpha(Theme.accent2, 0.07) }
                            GradientStop { position: 1; color: "transparent" }
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 12

                        // You
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14
                            Rectangle {
                                implicitWidth: 60
                                implicitHeight: 60
                                radius: 30
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: Theme.accent }
                                    GradientStop { position: 1; color: Theme.accent2 }
                                }
                                ClippingRectangle {
                                    anchors.fill: parent
                                    anchors.margins: 2.5
                                    radius: width / 2
                                    color: Theme.surface
                                    Image {
                                        anchors.fill: parent
                                        source: "file://" + Quickshell.env("HOME") + "/.face"
                                        sourceSize.width: 128
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                    }
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Label { text: root.greeting + ","; font.pixelSize: 12; color: Theme.subtext }
                                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: root.userName; font.pixelSize: 19; font.weight: Font.Bold }
                            }
                        }

                        // Time
                        ColumnLayout {
                            id: heroEnd
                            spacing: -2
                            Text {
                                text: Qt.formatDateTime(clock.date, Settings.bar.clock24 ? "HH:mm" : "h:mm")
                                font.family: Theme.font
                                font.pixelSize: 46
                                font.weight: Font.Light
                                font.letterSpacing: -1
                                color: Theme.text
                            }
                            Label { text: Qt.formatDateTime(clock.date, "dddd, d MMMM"); font.pixelSize: 12; color: Theme.accent }
                        }

                        // Now playing
                        Rectangle {
                            visible: root.nowPlayer !== null && root.nowPlayer.trackTitle !== ""
                            Layout.fillWidth: true
                            implicitHeight: 64
                            radius: 16
                            color: "#10ffffff"
                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 8
                                spacing: 10
                                ClippingRectangle {
                                    implicitWidth: 48
                                    implicitHeight: 48
                                    radius: 11
                                    color: Qt.alpha(Theme.accent, 0.2)
                                    Icon { anchors.centerIn: parent; text: "music_note"; size: 22; color: Theme.accent }
                                    Image {
                                        anchors.fill: parent
                                        source: root.nowPlayer ? root.nowPlayer.trackArtUrl || "" : ""
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        sourceSize.width: 96
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Label { Layout.fillWidth: true; elide: Text.ElideRight; text: root.nowPlayer ? root.nowPlayer.trackTitle : ""; font.pixelSize: 12; font.weight: Font.DemiBold }
                                    Label { Layout.fillWidth: true; elide: Text.ElideRight; text: root.nowPlayer ? root.nowPlayer.trackArtist || "" : ""; font.pixelSize: 10; color: Theme.subtext }
                                }
                                BarButton {
                                    implicitWidth: 30
                                    implicitHeight: 30
                                    radius: 15
                                    color: Theme.accent
                                    onClicked: Players.playPause()
                                    Icon { text: Players.current && Players.current.isPlaying ? "pause" : "play_arrow"; fill: true; size: 18; color: Theme.accentText }
                                }
                                BarButton {
                                    implicitWidth: 26
                                    implicitHeight: 30
                                    onClicked: Players.next()
                                    Icon { text: "skip_next"; fill: true; size: 18; color: Theme.subtext }
                                }
                            }
                        }

                        Item { Layout.fillHeight: true } // quick actions sit centered in the free space

                        // Quick actions
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 3
                            rowSpacing: 6
                            columnSpacing: 6
                            Repeater {
                                model: [
                                    { icon: "tune", label: "Settings", run: () => { root.open = false; Quickshell.execDetached(["qs", "ipc", "call", "settings", "open", ""]); } },
                                    { icon: "folder", label: "Files", run: () => root.run(["sh", "-c", Settings.apps.files]) },
                                    { icon: "terminal", label: "Terminal", run: () => root.run(["sh", "-c", Settings.apps.terminal]) },
                                    { icon: "screenshot_region", label: "Screenshot", run: () => root.run(["sh", "-c", "sleep 0.3; " + Quickshell.env("HOME") + "/.config/quickshell/scripts/capture.sh shot area"]) },
                                    { icon: "monitoring", label: "Monitor", run: () => { root.open = false; Quickshell.execDetached(["qs", "ipc", "call", "monitor", "toggle"]); } },
                                    { icon: "storefront", label: "Install", run: () => { search.text = ""; root.category = "Store"; } }
                                ]
                                delegate: Rectangle {
                                    id: qa
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 72
                                    radius: 14
                                    color: qaArea.containsMouse ? Qt.alpha(Theme.accent, 0.14) : "#08ffffff"
                                    border.color: qaArea.containsMouse ? Qt.alpha(Theme.accent, 0.4) : "transparent"
                                    border.width: 1
                                    scale: qaArea.pressed ? 0.95 : 1
                                    Behavior on scale { NumberAnimation { duration: 90 } }
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        spacing: 3
                                        Icon { Layout.alignment: Qt.AlignHCenter; text: qa.modelData.icon; size: 24; color: qaArea.containsMouse ? Theme.accent : Theme.text }
                                        Label { Layout.alignment: Qt.AlignHCenter; text: qa.modelData.label; font.pixelSize: 11; color: Theme.subtext }
                                    }
                                    MouseArea { id: qaArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: qa.modelData.run() }
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }

                        // Quick toggles
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            rowSpacing: 6
                            columnSpacing: 6
                            Repeater {
                                model: [
                                    { icon: "do_not_disturb_on", label: "Silent", on: Notifs.dnd, flip: () => Notifs.setDnd(!Notifs.dnd) },
                                    { icon: "nightlight", label: "Night light", on: Displays.nightMode, flip: () => Displays.nightMode = !Displays.nightMode },
                                    { icon: "coffee", label: "Keep awake", on: Idle.keepAwake, flip: () => Idle.keepAwake = !Idle.keepAwake },
                                    { icon: "picture_in_picture", label: "Floating", on: ShellState.floatMode, flip: () => Quickshell.execDetached(["hyprctl", "eval", "toggleFloatMode()"]) }
                                ]
                                delegate: Rectangle {
                                    id: tg
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 38
                                    radius: 12
                                    color: tg.modelData.on ? Qt.alpha(Theme.accent, 0.2) : tgArea.containsMouse ? Theme.hover : "#08ffffff"
                                    border.color: tg.modelData.on ? Qt.alpha(Theme.accent, 0.5) : "transparent"
                                    border.width: 1
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 8
                                        Icon { text: tg.modelData.icon; size: 16; fill: tg.modelData.on; color: tg.modelData.on ? Theme.accent : Theme.subtext }
                                        Label { Layout.fillWidth: true; elide: Text.ElideRight; text: tg.modelData.label; font.pixelSize: 11; color: tg.modelData.on ? Theme.text : Theme.subtext }
                                    }
                                    MouseArea { id: tgArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tg.modelData.flip() }
                                }
                            }
                        }

                        // Power: round buttons, the hovered one's name shows above
                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.powerHint || " "
                            font.pixelSize: 11
                            color: root.powerHint === "Shut down" ? Theme.red : Theme.subtext
                        }
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 8
                            Repeater {
                                model: [
                                    { icon: "lock", label: "Lock", run: () => root.run(["loginctl", "lock-session"]) },
                                    { icon: "bedtime", label: "Sleep", run: () => root.run(["systemctl", "suspend"]) },
                                    { icon: "logout", label: "Log out", run: () => { root.open = false; Hyprland.dispatch("hl.dsp.exit()"); } },
                                    { icon: "restart_alt", label: "Restart", run: () => root.run(["systemctl", "reboot"]) },
                                    { icon: "power_settings_new", label: "Shut down", run: () => root.run(["systemctl", "poweroff"]) }
                                ]
                                delegate: Rectangle {
                                    id: pw
                                    required property var modelData
                                    readonly property bool danger: modelData.icon === "power_settings_new"
                                    implicitWidth: 42
                                    implicitHeight: 42
                                    radius: 21
                                    color: pwArea.containsMouse ? (danger ? Qt.alpha(Theme.red, 0.22) : Theme.hover) : "#08ffffff"
                                    border.color: pwArea.containsMouse ? (danger ? Qt.alpha(Theme.red, 0.5) : Theme.border) : "transparent"
                                    border.width: 1
                                    scale: pwArea.pressed ? 0.9 : 1
                                    Behavior on scale { NumberAnimation { duration: 90 } }
                                    Icon { anchors.centerIn: parent; text: pw.modelData.icon; size: 19; color: pw.danger && pwArea.containsMouse ? Theme.red : Theme.text }
                                    MouseArea {
                                        id: pwArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onContainsMouseChanged: root.powerHint = containsMouse ? pw.modelData.label : (root.powerHint === pw.modelData.label ? "" : root.powerHint)
                                        onClicked: pw.modelData.run()
                                    }
                                }
                            }
                        }
                    }
                }

                // ================= Right: search, categories, apps =================
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 14

                    // Search
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 54
                        radius: 18
                        color: search.activeFocus ? Qt.alpha(Theme.accent, 0.07) : "#0dffffff"
                        Behavior on color { ColorAnimation { duration: 150 } }
                        border.color: search.activeFocus ? Qt.alpha(Theme.accent, 0.6) : Theme.border
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            spacing: 12

                            FujiLogo { size: 28; badge: true }

                            TextInput {
                                id: search

                                Layout.fillWidth: true
                                font.family: Theme.font
                                font.pixelSize: 16
                                color: Theme.text
                                selectionColor: Qt.alpha(Theme.accent, 0.4)
                                clip: true
                                onTextChanged: {
                                    root.query = text;
                                    grid.currentIndex = 0;
                                }

                                Keys.onPressed: event => {
                                    if (event.key === Qt.Key_Escape) {
                                        if (root.editorEntry !== undefined)
                                            root.editorEntry = undefined;
                                        else if (root.menuEntry)
                                            root.menuEntry = null;
                                        else if (search.text !== "")
                                            search.text = "";
                                        else
                                            root.open = false;
                                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                        if (!root.storeMode)
                                            root.launch(root.shown[grid.currentIndex]);
                                    } else if (event.key === Qt.Key_Down) {
                                        grid.moveCurrentIndexDown();
                                    } else if (event.key === Qt.Key_Up) {
                                        grid.moveCurrentIndexUp();
                                    } else if (event.key === Qt.Key_Right && search.cursorPosition === search.text.length) {
                                        grid.moveCurrentIndexRight();
                                    } else if (event.key === Qt.Key_Left && search.cursorPosition === 0) {
                                        grid.moveCurrentIndexLeft();
                                    } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                                        // Tab / Shift+Tab: next / previous category
                                        const i = root.sidebar.findIndex(c => c.id === root.category);
                                        const step = event.key === Qt.Key_Tab ? 1 : -1;
                                        root.category = root.sidebar[(i + step + root.sidebar.length) % root.sidebar.length].id;
                                        grid.currentIndex = 0;
                                    } else {
                                        return;
                                    }
                                    event.accepted = true;
                                }

                                Label {
                                    visible: search.text === ""
                                    text: root.storeMode ? "Search Flathub and Fedora packages…" : "Search apps…"
                                    color: Theme.subtext
                                    font.pixelSize: 16
                                    font.weight: Font.Normal
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Rectangle {
                                implicitWidth: hintLabel.implicitWidth + 14
                                implicitHeight: 22
                                radius: 6
                                color: "#10ffffff"
                                Label { id: hintLabel; anchors.centerIn: parent; text: "Tab · categories"; font.pixelSize: 10; color: Theme.subtext }
                            }
                        }
                    }

                    // Category pills
                    ListView {
                        id: categories
                        Layout.fillWidth: true
                        implicitHeight: 34
                        orientation: ListView.Horizontal
                        spacing: 6
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.sidebar
                        opacity: root.query.trim() !== "" && !root.storeMode ? 0.45 : 1
                        Behavior on opacity { NumberAnimation { duration: 150 } }

                        delegate: Rectangle {
                            id: cat
                            required property var modelData
                            required property int index
                            readonly property bool selected: (root.query.trim() === "" || root.storeMode) && root.category === modelData.id
                            onSelectedChanged: if (selected) categories.positionViewAtIndex(index, ListView.Contain)

                            width: catRow.implicitWidth + 24
                            height: 34
                            radius: 17
                            color: selected ? Qt.alpha(Theme.accent, 0.18) : catArea.containsMouse ? Theme.hover : "#08ffffff"
                            border.color: selected ? Qt.alpha(Theme.accent, 0.55) : Theme.border
                            border.width: 1
                            Behavior on color { ColorAnimation { duration: 120 } }

                            RowLayout {
                                id: catRow
                                anchors.centerIn: parent
                                spacing: 7
                                Icon { text: cat.modelData.icon; size: 16; fill: cat.selected; color: cat.selected ? Theme.accent : Theme.subtext }
                                Label { text: cat.modelData.label; font.pixelSize: 12; color: cat.selected ? Theme.accent : Theme.text }
                            }

                            MouseArea {
                                id: catArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    search.text = "";
                                    root.category = cat.modelData.id;
                                    grid.currentIndex = 0;
                                    search.forceActiveFocus();
                                }
                            }
                        }
                    }

                    StoreView {
                        visible: root.storeMode
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        results: root.storeResults
                        loading: Store.loading
                        query: root.query
                    }

                    GridView {
                        id: grid
                        visible: !root.storeMode

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        cellWidth: Math.floor(width / Math.max(4, Math.floor(width / 118)))
                        cellHeight: 118
                        model: root.shown
                        cacheBuffer: 400 // a few rows ready below
                        boundsBehavior: Flickable.StopAtBounds
                        highlightMoveDuration: 70
                        keyNavigationWraps: true

                        highlight: Rectangle {
                            radius: 18
                            color: Qt.alpha(Theme.accent, 0.14)
                            border.color: Qt.alpha(Theme.accent, 0.5)
                            border.width: 1
                        }

                        delegate: Item {
                            id: tile

                            required property var modelData
                            required property int index

                            width: grid.cellWidth
                            height: grid.cellHeight

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 3
                                radius: 18
                                color: tileArea.containsMouse && grid.currentIndex !== tile.index ? Theme.hover : "transparent"
                            }

                            Item {
                                id: tileBody
                                width: parent.width
                                height: parent.height

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    width: parent.width - 16
                                    spacing: 8

                                    Item {
                                        Layout.alignment: Qt.AlignHCenter
                                        implicitWidth: 52
                                        implicitHeight: 52

                                        IconImage {
                                            anchors.fill: parent
                                            asynchronous: true
                                            source: Apps.iconOf(tile.modelData)
                                            scale: tileArea.pressed ? 0.92 : tileArea.containsMouse ? 1.1 : 1
                                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                                        }

                                        Icon {
                                            visible: Apps.isFavorite(tile.modelData) && root.category !== "Favorites"
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.margins: -4
                                            text: "star"
                                            size: 14
                                            fill: true
                                            color: Theme.yellow
                                        }
                                    }

                                    Label {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        text: tile.modelData.name
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                        maximumLineCount: 2
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }

                            MouseArea {
                                id: tileArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        const p = tile.mapToItem(card, mouse.x, mouse.y);
                                        menu.x = Math.min(p.x, card.width - menu.width - 10);
                                        menu.y = Math.min(p.y, card.height - menu.height - 10);
                                        root.menuEntry = tile.modelData;
                                    } else {
                                        root.launch(tile.modelData);
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            anchors.centerIn: parent
                            visible: root.shown.length === 0
                            spacing: 8
                            Icon { Layout.alignment: Qt.AlignHCenter; text: root.query.trim() !== "" ? "search_off" : "star"; size: 40; color: Theme.dim }
                            Label {
                                Layout.alignment: Qt.AlignHCenter
                                color: Theme.subtext
                                text: root.query.trim() !== "" ? "No apps match “" + root.query + "”"
                                    : root.category === "Favorites" ? "No favorites yet: right click an app → Add to Favorites" : ""
                            }
                        }
                    }

                    // Footer
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 14
                        Label {
                            Layout.fillWidth: true
                            text: root.storeMode ? (Store.loaded ? Store.rows.length.toLocaleString(Qt.locale(), "f", 0) + " packages" : "") : root.query.trim() !== "" ? root.shown.length + " results" : root.shown.length + " apps"
                            color: Theme.subtext
                            font.pixelSize: 11
                        }
                        Repeater {
                            model: [["↵", "open"], ["↑↓←→", "move"], ["right click", "edit"], ["Esc", "close"]]
                            RowLayout {
                                required property var modelData
                                spacing: 5
                                Rectangle {
                                    implicitWidth: keyText.implicitWidth + 10
                                    implicitHeight: 18
                                    radius: 5
                                    color: "#12ffffff"
                                    Label { id: keyText; anchors.centerIn: parent; text: modelData[0]; font.pixelSize: 9; font.weight: Font.DemiBold }
                                }
                                Label { text: modelData[1]; font.pixelSize: 10; color: Theme.subtext }
                            }
                        }
                        BarButton {
                            implicitHeight: 26
                            onClicked: root.openEditor(null)
                            Icon { text: "add"; size: 15; color: Theme.accent }
                            Label { text: "Add app"; font.pixelSize: 11; color: Theme.accent }
                        }
                    }
                }
            }

            // While the right-click menu is open, any click outside it just closes it
            MouseArea {
                anchors.fill: parent
                visible: root.menuEntry !== null
                z: 9
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: root.menuEntry = null
                onWheel: root.menuEntry = null
            }

            // ---- Right-click menu ----
            Rectangle {
                id: menu

                visible: root.menuEntry !== null
                width: 230
                height: menuCol.implicitHeight + 12
                radius: 14
                color: Theme.surface2
                border.color: Theme.border
                border.width: 1
                z: 10

                MouseArea {
                    anchors.fill: parent
                }

                ColumnLayout {
                    id: menuCol
                    x: 6
                    y: 6
                    width: parent.width - 12
                    spacing: 1

                    Label {
                        Layout.fillWidth: true
                        Layout.margins: 6
                        elide: Text.ElideRight
                        text: root.menuEntry ? root.menuEntry.name : ""
                        font.weight: Font.DemiBold
                        color: Theme.subtext
                    }

                    MenuItem {
                        icon: "play_arrow"
                        text: "Open"
                        onTriggered: root.launch(root.menuEntry)
                    }

                    // The app's own actions, e.g. "New private window"
                    Repeater {
                        model: root.menuEntry ? root.menuEntry.actions : []
                        delegate: MenuItem {
                            required property var modelData
                            icon: "subdirectory_arrow_right"
                            text: modelData.name
                            onTriggered: {
                                root.open = false;
                                modelData.execute();
                            }
                        }
                    }

                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border; Layout.topMargin: 3; Layout.bottomMargin: 3 }

                    MenuItem {
                        icon: "star"
                        text: root.menuEntry && Apps.isFavorite(root.menuEntry) ? "Remove from Favorites" : "Add to Favorites"
                        onTriggered: {
                            Apps.toggleFavorite(root.menuEntry);
                            root.menuEntry = null;
                        }
                    }
                    MenuItem {
                        icon: "edit"
                        text: "Edit…"
                        onTriggered: root.openEditor(root.menuEntry)
                    }
                    MenuItem {
                        icon: "drive_file_move"
                        text: "Move to category"
                        trailingIcon: root.menuMoving ? "expand_less" : "expand_more"
                        onTriggered: root.menuMoving = !root.menuMoving
                    }

                    // Category list for "Move to category"
                    Repeater {
                        model: root.menuMoving ? Apps.categories : []
                        delegate: MenuItem {
                            required property var modelData
                            Layout.leftMargin: 16
                            icon: modelData.icon
                            text: modelData.label
                            current: root.menuEntry !== null && Apps.categoryOf(root.menuEntry) === modelData.id
                            onTriggered: {
                                Apps.moveTo(root.menuEntry, modelData.id);
                                root.menuEntry = null;
                            }
                        }
                    }

                    MenuItem {
                        icon: "folder_open"
                        text: "Show file location"
                        onTriggered: {
                            Apps.openLocation(root.menuEntry);
                            root.open = false;
                        }
                    }

                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.border; Layout.topMargin: 3; Layout.bottomMargin: 3 }

                    MenuItem {
                        icon: "undo"
                        text: "Restore original"
                        visible: root.menuEntry !== null && !root.menuEntry.id.startsWith("custom-")
                        onTriggered: {
                            Apps.restore(root.menuEntry);
                            root.menuEntry = null;
                        }
                    }
                    // Only when the app's package is known and safe to remove (pkg.sh which)
                    MenuItem {
                        visible: root.menuPkg !== null && root.menuPkg.removable && root.menuPkg.kind !== "custom"
                        icon: "delete_forever"
                        danger: true
                        text: root.confirmUninstall ? "Click again to uninstall"
                            : root.menuPkg ? "Uninstall" + (root.menuPkg.kind === "steam" ? " (Steam)" : root.menuPkg.kind === "flatpak" ? " (Flatpak)" : root.menuPkg.kind === "snap" ? " (Snap)" : " " + root.menuPkg.name) : ""
                        onTriggered: {
                            if (!root.confirmUninstall) {
                                root.confirmUninstall = true;
                                return;
                            }
                            Store.remove(root.menuPkg.kind, root.menuPkg.name);
                            root.menuEntry = null;
                            root.open = false;
                        }
                    }

                    MenuItem {
                        icon: "delete"
                        text: root.menuEntry && root.menuEntry.id.startsWith("custom-") ? "Delete app" : "Remove from menu"
                        danger: true
                        onTriggered: {
                            Apps.hide(root.menuEntry);
                            root.menuEntry = null;
                        }
                    }
                }
            }

            // ---- App editor (Edit… / Add app) ----
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                visible: root.editorEntry !== undefined
                color: "#b3101018"
                z: 20

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.editorEntry = undefined
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 420
                    height: edCol.implicitHeight + 32
                    radius: 20
                    color: Theme.surface2
                    border.color: Theme.border
                    border.width: 1

                    MouseArea {
                        anchors.fill: parent
                    }

                    ColumnLayout {
                        id: edCol
                        x: 16
                        y: 16
                        width: parent.width - 32
                        spacing: 10

                        RowLayout {
                            spacing: 10
                            IconImage {
                                implicitSize: 36
                                source: Apps.icon(edIcon.text)
                            }
                            Label {
                                text: root.editorEntry ? "Edit " + root.editorEntry.name : "Add an app"
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }
                        }

                        EditorField { id: edName; label: "Name"; placeholder: "e.g. Ravenfield" }
                        EditorField { id: edExec; label: "Command"; placeholder: "e.g. steam steam://rungameid/636480" }
                        EditorField { id: edIcon; label: "Icon"; placeholder: "icon name or /path/to/icon.png" }

                        Label { text: "Category"; font.pixelSize: 11; color: Theme.subtext }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 4

                            Repeater {
                                model: Apps.categories
                                delegate: BarButton {
                                    id: catChip
                                    required property var modelData
                                    readonly property bool chosen: root.editorCategory === modelData.id
                                    implicitHeight: 28
                                    color: chosen ? Qt.alpha(Theme.accent, 0.18) : Qt.alpha(Theme.text, 0.05)
                                    onClicked: root.editorCategory = modelData.id
                                    Icon { text: catChip.modelData.icon; size: 14; color: catChip.chosen ? Theme.accent : Theme.subtext }
                                    Label { text: catChip.modelData.label; font.pixelSize: 11; color: catChip.chosen ? Theme.accent : Theme.text }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            spacing: 6

                            Item { Layout.fillWidth: true }
                            BarButton {
                                implicitHeight: 30
                                onClicked: root.editorEntry = undefined
                                Label { text: "Cancel" }
                            }
                            BarButton {
                                implicitHeight: 30
                                color: Theme.accent
                                enabled: edName.text.trim() !== "" && edExec.text.trim() !== ""
                                onClicked: {
                                    Apps.save(root.editorEntry, {
                                        name: edName.text.trim(),
                                        exec: edExec.text.trim(),
                                        icon: edIcon.text.trim(),
                                        category: root.editorCategory
                                    });
                                    root.category = root.editorCategory;
                                    root.editorEntry = undefined;
                                    search.forceActiveFocus();
                                }
                                Label { text: "Save"; color: Theme.accentText; font.weight: Font.DemiBold }
                            }
                        }
                    }
                }
            }
        }
    }

    component MenuItem: Rectangle {
        id: item

        property string icon
        property string text
        property string trailingIcon
        property bool current: false
        property bool danger: false
        signal triggered

        Layout.fillWidth: true
        implicitHeight: 32
        radius: 8
        color: itemArea.containsMouse ? Theme.hover : "transparent"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 10
            Icon { text: item.icon; size: 16; color: item.danger ? Theme.red : item.current ? Theme.accent : Theme.subtext }
            Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: item.text
                color: item.danger ? Theme.red : item.current ? Theme.accent : Theme.text
            }
            Icon { visible: item.trailingIcon !== ""; text: item.trailingIcon; size: 16; color: Theme.subtext }
        }

        MouseArea {
            id: itemArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: item.triggered()
        }
    }

    // Labeled text field for the app editor
    component EditorField: ColumnLayout {
        property alias text: input.text
        property string label
        property string placeholder

        function forceActiveFocus() {
            input.forceActiveFocus();
        }

        Layout.fillWidth: true
        spacing: 3

        Label { text: parent.label; font.pixelSize: 11; color: Theme.subtext }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 32
            radius: 8
            color: Theme.surface
            border.color: input.activeFocus ? Qt.alpha(Theme.accent, 0.6) : Theme.border
            border.width: 1

            TextInput {
                id: input
                anchors.fill: parent
                anchors.leftMargin: 9
                anchors.rightMargin: 9
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.font
                font.pixelSize: 12
                color: Theme.text
                clip: true
                Keys.onEscapePressed: root.editorEntry = undefined

                Label {
                    visible: input.text === ""
                    text: parent.parent.parent.placeholder
                    color: Theme.subtext
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
}
