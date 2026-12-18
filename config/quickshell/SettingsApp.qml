import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Widgets

// Fuji Settings (Super+I): one place to change the look and behavior of the whole desktop.
// Values live in Settings.qml (~/.config/fuji/settings.json); Hyprland's part is applied live
// through ~/.config/hypr/fuji.lua. Each page is its own file (Set*.qml) built from the S*.qml
// pieces (SSection, SRow, SSwitch, SRange, SChoice, SChip, SButton, STextBox).
FloatingWindow {
    id: win

    title: "Fuji Settings"
    visible: false
    implicitWidth: 1100
    implicitHeight: 820
    // A normal window: keep it readable even with very see-through panels
    color: Qt.rgba(0.085, 0.085, 0.13, Math.max(0.94, Settings.theme.panelOpacity))

    property string page: "appearance"
    property string search: ""

    readonly property var pages: [
        { id: "appearance", icon: "palette", name: "Appearance", about: "Themes, glass, corners, fonts, wallpaper", keys: "theme accent color wallpaper font transparency opacity radius corners dark" },
        { id: "windows", icon: "select_window", name: "Windows", about: "Gaps, borders, glow, shadows, dimming, blur, animations, fullscreen", keys: "gaps border rounding glow shadow blur dim opacity animation speed tiling fullscreen move resize" },
        { id: "bar", icon: "top_panel_open", name: "Top bar", about: "Clock, the shy bar and what the bar shows", keys: "clock seconds 24 date weather media music agent claude title tray hide hover shy status icons order" },
        { id: "weather", icon: "partly_cloudy_day", name: "Weather", about: "On or off, units, your town", keys: "weather temperature forecast celsius fahrenheit units location city rain" },
        { id: "display", icon: "desktop_windows", name: "Displays", about: "Resolution, refresh rate, scale, rotation, arrangement, night light", keys: "monitor screen hz refresh scale brightness night light resolution rotation mirror vrr arrangement" },
        { id: "sound", icon: "volume_up", name: "Sound", about: "Devices, app volumes, sound cards, volume keys", keys: "audio volume speaker headphones microphone mic output input profile hdmi" },
        { id: "network", icon: "wifi", name: "Wi-Fi & network", about: "Networks, saved networks, hotspot, airplane mode", keys: "wifi wireless internet dns vpn ethernet ip hotspot airplane hidden saved" },
        { id: "bluetooth", icon: "bluetooth", name: "Bluetooth", about: "Pair, connect, trust and forget devices", keys: "bluetooth pair headphones mouse keyboard devices trust forget" },
        { id: "input", icon: "keyboard", name: "Keyboard & mouse", about: "Layouts, typing, pointer speed, scrolling, touchpad, cursor", keys: "keyboard layout language mouse touchpad scroll natural sensitivity speed cursor repeat tap caps left handed" },
        { id: "notifications", icon: "notifications", name: "Notifications", about: "Do not disturb, position, pop-up time, muted apps", keys: "notifications dnd do not disturb popup silent mute position" },
        { id: "power", icon: "battery_full", name: "Power & lock", about: "Power mode, battery care, keep awake, lock and sleep", keys: "battery power profile lock sleep idle suspend screen off devices conservation awake caffeine" },
        { id: "apps", icon: "apps", name: "Default apps", about: "Terminal, files, browser, editor", keys: "default apps terminal browser file manager editor" },
        { id: "shortcuts", icon: "keyboard_command_key", name: "Shortcuts", about: "Change any shortcut or add your own", keys: "shortcuts keybinds keys hotkeys bindings custom" },
        { id: "about", icon: "info", name: "About Fuji", about: "Name, fastfetch, accounts, system, updates", keys: "about fuji name tagline system version fastfetch logo profile picture avatar account user password email update" }
    ]
    readonly property var shownPages: search === "" ? pages : pages.filter(p => (p.name + " " + p.about + " " + p.keys).toLowerCase().includes(search.toLowerCase()))
    readonly property var current: pages.find(p => p.id === page) || pages[0]

    function open(name) {
        if (name && pages.some(p => p.id === name))
            page = name;
        const t = Hyprland.toplevels.values.find(t => t.title === win.title);
        if (win.visible && t) {
            ShellState.focusWindow(t.address);
        } else {
            win.visible = false; // closed with Super+W doesn't reset `visible`
            win.visible = true;
        }
    }
    function toggle() {
        const t = Hyprland.toplevels.values.find(t => t.title === win.title);
        if (win.visible && t && Hyprland.activeToplevel === t)
            win.visible = false;
        else
            open("");
    }

    GlobalShortcut {
        name: "settings"
        description: "Fuji Settings"
        onPressed: win.toggle()
    }

    IpcHandler {
        target: "settings"
        function open(page: string): void { win.open(page); }
        function toggle(): void { win.toggle(); }
    }

    // Name shown in the sidebar (fastfetch brand)
    property string brandName: "fuji"
    FileView {
        path: Quickshell.env("HOME") + "/.config/fastfetch/brand.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { win.brandName = JSON.parse(text()).name || "fuji"; } catch (e) {} }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ---- Sidebar ----
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 260
            color: "#10000000"

            ColumnLayout {
                anchors { fill: parent; margins: 14 }
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    Layout.bottomMargin: 2
                    spacing: 12
                    FujiLogo { size: 42; badge: true }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: -1
                        Text {
                            // long names shrink to fit, then end with "…"
                            Layout.fillWidth: true
                            text: win.brandName.toUpperCase()
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 12
                            elide: Text.ElideRight
                            font.family: Theme.font
                            font.pixelSize: 19
                            font.weight: Font.Black
                            font.letterSpacing: 4
                            color: Theme.text
                        }
                        Label { text: "Settings"; color: Theme.accent; font.pixelSize: 12; font.weight: Font.DemiBold }
                    }
                }

                // Search
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: 10
                    color: "#12ffffff"
                    border.width: 1
                    border.color: searchInput.activeFocus ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55) : Theme.border
                    RowLayout {
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        spacing: 8
                        Icon { text: "search"; size: 16; color: Theme.subtext }
                        TextInput {
                            id: searchInput
                            Layout.fillWidth: true
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 12
                            clip: true
                            onTextChanged: {
                                win.search = text;
                                if (win.shownPages.length > 0 && !win.shownPages.some(p => p.id === win.page))
                                    win.page = win.shownPages[0].id;
                            }
                            Keys.onEscapePressed: text = ""
                            Label { visible: !parent.text; text: "Search settings"; color: Theme.dim; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 2
                    model: win.shownPages
                    boundsBehavior: Flickable.StopAtBounds
                    delegate: Column {
                      id: navWrap
                      required property var modelData
                      width: ListView.view.width
                      // Group heading above the first page of each group (not while searching)
                      readonly property string group: win.search === "" ? (({ appearance: "PERSONALIZE", display: "HARDWARE", notifications: "SYSTEM" })[modelData.id] || "") : ""
                      Item {
                        width: parent.width
                        height: navWrap.group ? (navWrap.modelData.id === "appearance" ? 22 : 34) : 0
                        Label {
                            anchors { left: parent.left; bottom: parent.bottom; leftMargin: 14; bottomMargin: 6 }
                            text: navWrap.group
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.4
                            color: Theme.subtext
                        }
                      }
                      Rectangle {
                        id: navItem
                        readonly property var modelData: navWrap.modelData
                        readonly property bool selected: win.page === modelData.id
                        width: parent.width
                        height: 38
                        radius: 10
                        color: selected ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14) : navMouse.containsMouse ? Theme.hover : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Rectangle {
                            visible: navItem.selected
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                            width: 3; height: 18; radius: 2
                            gradient: Gradient {
                                GradientStop { position: 0; color: Theme.accent }
                                GradientStop { position: 1; color: Theme.accent2 }
                            }
                        }
                        RowLayout {
                            anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
                            spacing: 12
                            Icon { text: navItem.modelData.icon; size: 19; color: navItem.selected ? Theme.accent : Theme.subtext }
                            Label {
                                Layout.fillWidth: true
                                text: navItem.modelData.name
                                font.pixelSize: 13
                                font.weight: navItem.selected ? Font.DemiBold : Font.Medium
                                color: navItem.selected ? Theme.text : "#b8c0dd"
                                elide: Text.ElideRight
                            }
                        }
                        MouseArea { id: navMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.page = navItem.modelData.id }
                    }
                    }
                }
            }
        }

        Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: Theme.border }

        // ---- Page ----
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Flickable {
                id: pageFlick
                anchors.fill: parent
                clip: true
                contentWidth: width
                contentHeight: pageColumn.implicitHeight + 56
                boundsBehavior: Flickable.StopAtBounds
                flickDeceleration: 4000
                maximumFlickVelocity: 5000

                Connections {
                    target: win
                    function onPageChanged() {
                        pageFlick.contentY = 0;
                        pageFade.restart();
                    }
                }

                ColumnLayout {
                    id: pageColumn
                    x: 32
                    y: 28
                    width: Math.min(pageFlick.width - 64, 780)
                    spacing: 22

                    NumberAnimation { id: pageFade; target: pageColumn; property: "opacity"; from: 0.2; to: 1; duration: 180; easing.type: Easing.OutCubic }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 92
                        radius: 20
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.16) }
                            GradientStop { position: 1; color: Qt.alpha(Theme.accent2, 0.04) }
                        }
                        border.color: Theme.border
                        border.width: 1
                        RowLayout {
                            anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                            spacing: 16
                            Rectangle {
                                implicitWidth: 52
                                implicitHeight: 52
                                radius: 16
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: Theme.accent }
                                    GradientStop { position: 1; color: Theme.accent2 }
                                }
                                Icon { anchors.centerIn: parent; text: win.current.icon; size: 28; color: Theme.accentText }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 3
                                Label { text: win.current.name; font.pixelSize: 24; font.weight: Font.Bold }
                                Label { Layout.fillWidth: true; elide: Text.ElideRight; text: win.current.about; font.pixelSize: 13; color: Theme.subtext }
                            }
                        }
                    }

                    Loader {
                        Layout.fillWidth: true
                        asynchronous: false
                        sourceComponent: ({
                            appearance: pAppearance, windows: pWindows, bar: pBar, weather: pWeather, display: pDisplays, sound: pSound,
                            network: pNetwork, bluetooth: pBluetooth, input: pInput, notifications: pNotifications,
                            power: pPower, apps: pApps, shortcuts: pShortcuts, about: pAbout
                        })[win.page]
                    }
                }
            }

            // Scrollbar: shows the position, drag or click it to scroll
            Item {
                id: scrollbar
                anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: 4 }
                width: 10
                visible: pageFlick.contentHeight > pageFlick.height
                readonly property real ratio: pageFlick.height / Math.max(pageFlick.contentHeight, 1)
                readonly property real maxY: Math.max(pageFlick.contentHeight - pageFlick.height, 1)

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: barMouse.containsMouse || barMouse.pressed ? "#0cffffff" : "transparent"
                }
                Rectangle {
                    id: thumb
                    x: 2
                    width: barMouse.containsMouse || barMouse.pressed ? 8 : 5
                    height: Math.max(40, scrollbar.height * scrollbar.ratio)
                    y: (scrollbar.height - height) * (pageFlick.contentY / scrollbar.maxY)
                    radius: width / 2
                    color: barMouse.pressed ? Theme.accent : Qt.rgba(1, 1, 1, pageFlick.moving || barMouse.containsMouse ? 0.35 : 0.18)
                    Behavior on width { NumberAnimation { duration: 120 } }
                    Behavior on color { ColorAnimation { duration: 150 } }
                }
                MouseArea {
                    id: barMouse
                    anchors.fill: parent
                    anchors.leftMargin: -4
                    hoverEnabled: true
                    property real grab: 0
                    function scrollTo(y) {
                        const t = Math.max(0, Math.min(1, (y - grab) / Math.max(scrollbar.height - thumb.height, 1)));
                        pageFlick.contentY = t * scrollbar.maxY;
                    }
                    onPressed: mouse => {
                        // On the thumb: keep the grab point; elsewhere: jump there
                        grab = mouse.y >= thumb.y && mouse.y <= thumb.y + thumb.height ? mouse.y - thumb.y : thumb.height / 2;
                        scrollTo(mouse.y);
                    }
                    onPositionChanged: mouse => { if (pressed) scrollTo(mouse.y); }
                }
            }
        }
    }

    Component { id: pAppearance; SetAppearance {} }
    Component { id: pWindows; SetWindows {} }
    Component { id: pBar; SetBar {} }
    Component { id: pWeather; SetWeather {} }
    Component { id: pDisplays; SetDisplays {} }
    Component { id: pSound; SetSound {} }
    Component { id: pNetwork; SetNetwork {} }
    Component { id: pBluetooth; SetBluetooth {} }
    Component { id: pInput; SetInput {} }
    Component { id: pNotifications; SetNotifications {} }
    Component { id: pPower; SetPower {} }
    Component { id: pApps; SetApps {} }
    Component { id: pShortcuts; SetShortcuts {} }
    Component { id: pAbout; SetAbout {} }
}
