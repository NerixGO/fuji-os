import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

// Fuji Settings → Appearance
ColumnLayout {
    id: page
    spacing: 22

    property string fontFilter: ""
    // Every installed family, minus the odd ones (symbol / emoji / fallback fonts)
    readonly property var allFonts: Qt.fontFamilies().filter(f => !/emoji|symbol|awesome|material|nerd|droid sans fallback|^noto (color|sans (cjk|symbols|math|mono cjk))|^\./i.test(f))
    // A short list of good interface fonts (the ones installed); typing searches all of them
    readonly property var picks: ["Inter Variable", "Inter", "Adwaita Sans", "Noto Sans", "Cantarell", "Montserrat", "Comfortaa", "Fira Sans",
        "Ubuntu", "Roboto", "Open Sans", "DejaVu Sans", "Liberation Sans", "Noto Serif",
        "JetBrains Mono", "Hack", "Adwaita Mono", "DejaVu Sans Mono", "Noto Sans Mono", "Liberation Mono"]
        .filter(f => allFonts.includes(f)).slice(0, 14)
    readonly property var shownFonts: fontFilter ? allFonts.filter(f => f.toLowerCase().includes(fontFilter.toLowerCase())).slice(0, 16)
        : (picks.includes(Settings.theme.font) ? picks : picks.concat([Settings.theme.font]))

    SSection {
        title: "Color theme"
        hint: "accents for the bar, panels, borders, glow and the agent"
        resetGroup: "theme"
        resetKeys: ["preset", "accent", "accent2"]
        GridLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            columns: 4
            rowSpacing: 10
            columnSpacing: 10
            Repeater {
                model: Settings.presets
                Rectangle {
                    id: sw
                    required property var modelData
                    readonly property bool selected: Settings.theme.preset === modelData.id
                    Layout.fillWidth: true
                    implicitHeight: 70
                    radius: 12
                    color: swMouse.containsMouse ? "#14ffffff" : "#0affffff"
                    border.width: selected ? 2 : 1
                    border.color: selected ? modelData.accent : Theme.border
                    scale: swMouse.pressed ? 0.96 : 1
                    Behavior on scale { NumberAnimation { duration: 90 } }
                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 8
                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            implicitWidth: 58; implicitHeight: 20; radius: 10
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: sw.modelData.accent }
                                GradientStop { position: 1; color: sw.modelData.accent2 }
                            }
                        }
                        Label { Layout.alignment: Qt.AlignHCenter; text: sw.modelData.name; font.pixelSize: 12; color: sw.selected ? Theme.text : Theme.subtext }
                    }
                    MouseArea {
                        id: swMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { Settings.setPreset(sw.modelData); Settings.save(); }
                    }
                }
            }
        }
        SRow {
            icon: "colorize"
            title: "Custom colors"
            subtitle: "Hex codes; the gradient goes from the first to the second"
            Rectangle { implicitWidth: 24; implicitHeight: 24; radius: 12; color: Theme.accent; border.width: 1; border.color: Theme.border }
            STextBox {
                implicitWidth: 92
                mono: true
                text: Settings.theme.accent
                onAccepted: t => { if (/^#?[0-9a-fA-F]{6}$/.test(t) && t.replace("#", "") !== Settings.theme.accent.replace("#", "")) { Settings.theme.accent = t.startsWith("#") ? t : "#" + t; Settings.theme.preset = "custom"; Settings.save(); } }
            }
            Rectangle { implicitWidth: 24; implicitHeight: 24; radius: 12; color: Theme.accent2; border.width: 1; border.color: Theme.border }
            STextBox {
                implicitWidth: 92
                mono: true
                text: Settings.theme.accent2
                onAccepted: t => { if (/^#?[0-9a-fA-F]{6}$/.test(t) && t.replace("#", "") !== Settings.theme.accent2.replace("#", "")) { Settings.theme.accent2 = t.startsWith("#") ? t : "#" + t; Settings.theme.preset = "custom"; Settings.save(); } }
            }
        }
    }

    SSection {
        title: "Glass & shape"
        resetGroup: "theme"
        resetKeys: ["barOpacity", "panelOpacity", "radius"]
        SRange {
            divider: false
            icon: "blur_on"
            title: "Bar transparency"
            subtitle: "How solid the bar islands are"
            from: 0.3; to: 1; step: 0.05; percent: true
            value: Settings.theme.barOpacity
            onChanged: v => { Settings.theme.barOpacity = v; Settings.save(); }
        }
        SRange {
            icon: "layers"
            title: "Panel transparency"
            subtitle: "Pop-ups, launcher, menus and this window"
            from: 0.5; to: 1; step: 0.02; percent: true
            value: Settings.theme.panelOpacity
            onChanged: v => { Settings.theme.panelOpacity = v; Settings.save(); }
        }
        SRange {
            icon: "rounded_corner"
            title: "Corner radius"
            subtitle: "Bar islands, panels and cards (window corners: Windows page)"
            from: 0; to: 20; step: 1; unit: " px"
            value: Settings.theme.radius
            onChanged: v => { Settings.theme.radius = v; Settings.save(); }
        }
    }

    SSection {
        title: "Font"
        hint: Settings.theme.font
        resetGroup: "theme"
        resetKeys: ["font"]
        SRow {
            divider: false
            icon: "search"
            title: "Other fonts"
            subtitle: "Type to search all " + page.allFonts.length + " installed fonts"
            STextBox {
                implicitWidth: 240
                placeholder: "Type a name…"
                onTextChanged: page.fontFilter = text
            }
        }
        Flow {
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 8
            Repeater {
                model: page.shownFonts
                SChip {
                    required property string modelData
                    text: modelData
                    font: modelData
                    active: Settings.theme.font === modelData
                    onClicked: { Settings.theme.font = modelData; Settings.save(); }
                }
            }
        }
    }

    SSection {
        title: "Wallpaper"
        hint: Wallpaper.folder.replace(Quickshell.env("HOME"), "~")
        GridLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            columns: 3
            rowSpacing: 10
            columnSpacing: 10
            Repeater {
                model: Wallpaper.files
                ClippingRectangle {
                    id: wp
                    required property string modelData
                    readonly property bool selected: Wallpaper.current === modelData
                    Layout.fillWidth: true
                    implicitHeight: width * 9 / 16
                    radius: 12
                    color: Theme.surface
                    border.width: selected ? 3 : 0
                    border.color: Theme.accent
                    Image {
                        anchors.fill: parent
                        anchors.margins: wp.selected ? 3 : 0
                        source: "file://" + wp.modelData
                        sourceSize: Qt.size(360, 202)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    Rectangle { anchors.fill: parent; color: wpMouse.containsMouse ? "#22ffffff" : "transparent" }
                    MouseArea { id: wpMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Wallpaper.set(wp.modelData) }
                }
            }
        }
        SRow {
            icon: "folder_open"
            title: "Wallpaper folder"
            subtitle: "Drop images here and they show up above"
            SButton { text: "Open folder"; onClicked: Settings.openFolder(Wallpaper.folder) }
            SButton { text: "Refresh"; onClicked: Wallpaper.refresh() }
        }
    }
}
