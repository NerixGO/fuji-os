import QtQuick
import QtQuick.Layouts

// Configured layouts (click = switch, trash = remove) and "Add layout" with search
ColumnLayout {
    id: root

    property bool active: false
    property bool adding: false

    readonly property var matches: {
        const q = search.text.trim().toLowerCase();
        return Keyboard.catalog.filter(c => !Keyboard.layouts.includes(c.code) && (q === "" || c.name.toLowerCase().includes(q) || c.code.startsWith(q)));
    }

    Layout.fillWidth: true
    spacing: 6

    onActiveChanged: if (!active) adding = false
    onAddingChanged: {
        search.text = "";
        if (adding)
            search.forceActiveFocus();
    }

    PanelHeader {
        icon: "keyboard"
        title: "Keyboard layouts"
    }

    Repeater {
        model: Keyboard.layouts

        delegate: PanelRow {
            required property string modelData
            required property int index

            icon: index === Keyboard.activeIndex ? "check_circle" : "radio_button_unchecked"
            title: Keyboard.nameOf(modelData)
            subtitle: modelData.toUpperCase()
            active: index === Keyboard.activeIndex
            onClicked: Keyboard.switchTo(index)

            BarButton {
                visible: Keyboard.layouts.length > 1
                implicitWidth: 26
                onClicked: Keyboard.remove(index)
                Icon { text: "delete"; size: 15; color: Theme.subtext }
            }
        }
    }

    PanelRow {
        icon: root.adding ? "close" : "add"
        title: root.adding ? "Cancel" : "Add layout"
        onClicked: root.adding = !root.adding
    }

    Rectangle {
        visible: root.adding
        Layout.fillWidth: true
        implicitHeight: 34
        radius: Theme.cardRadius
        color: Theme.card
        border.color: search.activeFocus ? Qt.alpha(Theme.accent, 0.6) : Theme.border
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            Icon { text: "search"; size: 16; color: Theme.subtext }

            TextInput {
                id: search

                Layout.fillWidth: true
                font.family: Theme.font
                font.pixelSize: 12
                color: Theme.text
                clip: true
                Keys.onEscapePressed: root.adding = false
                onAccepted: if (root.matches.length > 0) {
                    const code = root.matches[0].code;
                    root.adding = false;
                    Keyboard.add(code);
                }

                Label {
                    visible: search.text === ""
                    text: "Search languages…"
                    color: Theme.subtext
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    ListView {
        id: list

        visible: root.adding
        Layout.fillWidth: true
        implicitHeight: Math.min(contentHeight, 240)
        clip: true
        spacing: 2
        boundsBehavior: Flickable.StopAtBounds
        model: root.adding ? root.matches : []

        delegate: PanelRow {
            required property var modelData

            width: list.width
            title: modelData.name
            subtitle: modelData.code.toUpperCase()
            onClicked: {
                // Close the list first: adding rebuilds it, which destroys this row mid-handler
                const code = modelData.code;
                root.adding = false;
                Keyboard.add(code);
            }
        }
    }
}
