import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import Quickshell.Wayland
import Quickshell.Widgets

// Fuji's password prompt for admin actions (polkit: pkexec, Fuji Settings, system tools…), in the
// theme's colors instead of hyprpolkitagent's plain dialog. If this agent can't register (another one
// is running), hyprpolkitagent is started instead, so prompts never stop working.
Scope {
    id: root

    readonly property var flow: agent.flow
    readonly property bool open: flow !== null && flow !== undefined
    property bool wrong: false // last try failed: shake + red message
    property bool showPassword: false
    property bool showDetails: false

    // A friendlier title for the usual requests
    readonly property string title: {
        const id = flow ? flow.actionId : "";
        if (id === "org.freedesktop.policykit.exec")
            return "Run a command as administrator";
        if (id.startsWith("org.freedesktop.packagekit") || id.includes("dnf"))
            return "Install or update software";
        if (id.startsWith("org.freedesktop.NetworkManager"))
            return "Change network settings";
        if (id.startsWith("org.freedesktop.accounts"))
            return "Change an account";
        if (id.startsWith("org.freedesktop.systemd1") || id.startsWith("org.freedesktop.login1"))
            return "Change system services";
        if (id.startsWith("org.freedesktop.udisks2"))
            return "Manage disks";
        return "Authentication required";
    }

    PolkitAgent {
        id: agent
    }

    // Safety net: no registration after a few seconds → the old agent
    Timer {
        running: true
        interval: 4000
        onTriggered: if (!agent.isRegistered) fallback.running = true
    }
    Process {
        id: fallback
        command: ["sh", "-c", "pgrep -x hyprpolkitagent >/dev/null || exec /usr/libexec/hyprpolkitagent"]
    }

    Connections {
        target: root.flow
        ignoreUnknownSignals: true
        function onFailedChanged() {
            if (root.flow && root.flow.failed) {
                root.wrong = true;
                shake.restart();
                password.text = "";
            }
        }
    }
    onOpenChanged: {
        wrong = false;
        showPassword = false;
        showDetails = false;
        password.text = "";
        if (open)
            focusLater.restart();
    }
    Timer {
        id: focusLater
        interval: 60
        onTriggered: password.forceActiveFocus()
    }

    function submit() {
        if (!flow || password.text === "")
            return;
        wrong = false;
        flow.submit(password.text);
    }
    function cancel() {
        if (flow)
            flow.cancelAuthenticationRequest();
    }

    PanelWindow {
        id: window
        GrabWhileOpen { on: root.open; windows: [window] } // a click outside never cancels the password prompt

        visible: root.open
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "fuji-polkit"
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        // Dimmed screen behind the card
        Rectangle {
            anchors.fill: parent
            color: "#99000000"
            opacity: root.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
        }

        Rectangle {
            id: card

            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 0
            width: 460
            height: col.implicitHeight + 48
            radius: 26
            color: Qt.rgba(0.085, 0.085, 0.13, 1)
            border.color: root.wrong ? Qt.alpha(Theme.red, 0.6) : Qt.alpha(Theme.accent, 0.35)
            border.width: 1
            scale: root.open ? 1 : 0.95
            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }

            // Soft accent glow at the top
            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 120
                radius: parent.radius
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.16) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }

            SequentialAnimation {
                id: shake
                NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: -12; duration: 50 }
                NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: 10; duration: 60 }
                NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: -6; duration: 60 }
                NumberAnimation { target: card; property: "anchors.horizontalCenterOffset"; to: 0; duration: 60 }
            }

            ColumnLayout {
                id: col
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
                spacing: 14

                // You + a lock badge, what's asking
                RowLayout {
                    spacing: 16
                    Item {
                        implicitWidth: 60
                        implicitHeight: 60
                        Rectangle {
                            anchors.fill: parent
                            radius: 30
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: Theme.accent }
                                GradientStop { position: 1; color: Theme.accent2 }
                            }
                        }
                        ClippingRectangle {
                            anchors { fill: parent; margins: 3 }
                            radius: width / 2
                            color: Theme.surface
                            Image {
                                id: face
                                anchors.fill: parent
                                source: "file://" + Quickshell.env("HOME") + "/.face"
                                sourceSize: Qt.size(120, 120)
                                fillMode: Image.PreserveAspectCrop
                                cache: false
                            }
                            Icon { anchors.centerIn: parent; visible: face.status !== Image.Ready; text: "person"; size: 30; color: Theme.subtext }
                        }
                        Rectangle { // lock badge
                            anchors { right: parent.right; bottom: parent.bottom; rightMargin: -3; bottomMargin: -3 }
                            width: 26
                            height: 26
                            radius: 13
                            color: root.wrong ? Theme.red : Theme.accent
                            border.color: Qt.rgba(0.085, 0.085, 0.13, 1)
                            border.width: 3
                            Icon { anchors.centerIn: parent; text: root.wrong ? "priority_high" : "lock"; fill: true; size: 13; color: Theme.accentText }
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        RowLayout {
                            spacing: 6
                            FujiLogo { size: 14; badge: true }
                            Label { text: "FUJI OS  ·  SECURITY"; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 1.3; color: Theme.subtext }
                        }
                        Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: root.title; font.pixelSize: 17; font.weight: Font.Bold }
                        Label {
                            text: root.flow && root.flow.selectedIdentity ? "as " + root.flow.selectedIdentity.displayName : "Enter your password to continue"
                            font.pixelSize: 11
                            color: Theme.subtext
                        }
                    }
                }

                // What's asking (and the exact action, on request)
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: msgCol.implicitHeight + 20
                    radius: 14
                    color: Qt.rgba(1, 1, 1, 0.04)
                    border.color: Theme.border
                    border.width: 1
                    ColumnLayout {
                        id: msgCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                        spacing: 6
                        Label {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: root.flow ? root.flow.message : ""
                            font.pixelSize: 12
                            color: Theme.text
                        }
                        BarButton {
                            implicitHeight: 20
                            onClicked: root.showDetails = !root.showDetails
                            Icon { text: root.showDetails ? "expand_less" : "expand_more"; size: 14; color: Theme.subtext }
                            Label { text: "Details"; font.pixelSize: 10; color: Theme.subtext }
                        }
                        Label {
                            visible: root.showDetails
                            Layout.fillWidth: true
                            wrapMode: Text.WrapAnywhere
                            text: root.flow ? root.flow.actionId : ""
                            font.family: "monospace"
                            font.pixelSize: 10
                            color: Theme.subtext
                        }
                    }
                }

                // Who authenticates (several admins: pick one)
                Flow {
                    visible: root.flow !== null && root.flow.identities.length > 1
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: root.flow ? root.flow.identities : []
                        delegate: BarButton {
                            required property var modelData
                            implicitHeight: 28
                            active: root.flow && root.flow.selectedIdentity === modelData
                            onClicked: root.flow.selectedIdentity = modelData
                            Icon { text: "person"; size: 15; color: parent.active ? Theme.accent : Theme.subtext }
                            Label { text: modelData.displayName; font.pixelSize: 11 }
                        }
                    }
                }
                // Password
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 48
                    radius: 16
                    color: Qt.rgba(1, 1, 1, 0.06)
                    border.color: root.wrong ? Theme.red : password.activeFocus ? Qt.alpha(Theme.accent, 0.8) : Theme.border
                    border.width: 1

                    RowLayout {
                        anchors { fill: parent; leftMargin: 14; rightMargin: 10 }
                        spacing: 10
                        Icon { text: "key"; size: 18; color: Theme.subtext }
                        TextInput {
                            id: password
                            Layout.fillWidth: true
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: root.showPassword || (root.flow && root.flow.responseVisible) ? TextInput.Normal : TextInput.Password
                            passwordCharacter: "●"
                            font.family: Theme.font
                            font.pixelSize: 14
                            color: Theme.text
                            clip: true
                            enabled: root.flow !== null && root.flow.isResponseRequired
                            onAccepted: root.submit()
                            Keys.onEscapePressed: root.cancel()
                            Label {
                                visible: password.text === ""
                                anchors.verticalCenter: parent.verticalCenter
                                // placeholder
                                text: root.flow && root.flow.inputPrompt ? root.flow.inputPrompt.replace(/:\s*$/, "") : "Password"
                                color: Theme.subtext
                                font.pixelSize: 13
                            }
                        }
                        BarButton {
                            implicitWidth: 30
                            implicitHeight: 30
                            radius: 15
                            onClicked: root.showPassword = !root.showPassword
                            Icon { text: root.showPassword ? "visibility_off" : "visibility"; size: 17; color: Theme.subtext }
                        }
                    }
                }

                // Errors / extra info from polkit ("Sorry, try again")
                Label {
                    visible: text !== ""
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: root.wrong ? "Wrong password, try again" : root.flow && root.flow.supplementaryMessage ? root.flow.supplementaryMessage : ""
                    font.pixelSize: 11
                    color: root.wrong || (root.flow && root.flow.supplementaryIsError) ? Theme.red : Theme.subtext
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 8
                    BarButton {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: 40
                        radius: 20
                        color: Qt.rgba(1, 1, 1, 0.06)
                        onClicked: root.cancel()
                        Label { text: "Cancel"; font.pixelSize: 13 }
                    }
                    BarButton {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: 40
                        radius: 20
                        enabled: password.text !== ""
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Theme.accent }
                            GradientStop { position: 1; color: Theme.accent2 }
                        }
                        onClicked: root.submit()
                        Icon { text: "lock_open"; size: 16; color: Theme.accentText }
                        Label { text: "Unlock"; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.accentText }
                    }
                }
            }
        }
    }
}
