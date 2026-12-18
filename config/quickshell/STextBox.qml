import QtQuick

// Fuji Settings: one-line text field; `accepted` on Enter or when it loses focus
Rectangle {
    id: tb
    property alias text: input.text
    property alias echoMode: input.echoMode
    property alias maximumLength: input.maximumLength
    property string placeholder: ""
    property bool mono: false
    signal accepted(string text)
    implicitWidth: 220
    implicitHeight: 32
    radius: 9
    color: "#12ffffff"
    border.width: 1
    border.color: input.activeFocus ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.6) : Theme.border
    function focusInput() { input.forceActiveFocus(); }
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.text
        font.family: tb.mono ? "monospace" : Theme.font
        font.pixelSize: 12
        clip: true
        selectByMouse: true
        onAccepted: tb.accepted(text)
        onActiveFocusChanged: if (!activeFocus) tb.accepted(text)
        Label { visible: !parent.text && !parent.activeFocus; text: tb.placeholder; color: Theme.dim; anchors.verticalCenter: parent.verticalCenter }
    }
}
