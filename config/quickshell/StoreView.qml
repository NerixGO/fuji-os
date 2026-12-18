import QtQuick
import QtQuick.Layouts
import Quickshell

// "Install apps": search results from Flathub + Fedora repos, with Install buttons.
// Installing opens a terminal where dnf / flatpak show exactly what they'll do and ask to confirm.
Item {
    id: root

    property var results: []
    property bool loading: false
    property string query: ""

    ListView {
        id: list

        anchors.fill: parent
        clip: true
        spacing: 4
        boundsBehavior: Flickable.StopAtBounds
        model: root.results

        header: Label {
            width: list.width
            bottomPadding: 8
            text: root.query.trim() === "" ? "Popular desktop apps from Flathub — type to search everything" : root.results.length + " results"
            font.pixelSize: 11
            color: Theme.subtext
        }

        delegate: Rectangle {
            id: row

            required property var modelData
            readonly property bool flathub: modelData.source === "flatpak"
            readonly property string icon: Store.iconFor(modelData)

            width: list.width
            height: 56
            radius: 12
            color: rowArea.containsMouse ? Theme.hover : "transparent"

            MouseArea {
                id: rowArea
                anchors.fill: parent
                hoverEnabled: true
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 12

                Rectangle {
                    implicitWidth: 36
                    implicitHeight: 36
                    radius: 10
                    color: row.icon ? "transparent" : row.flathub ? Qt.alpha("#4a86cf", 0.2) : Qt.alpha("#3c6eb4", 0.2)
                    Image {
                        anchors.fill: parent
                        visible: row.icon !== ""
                        source: row.icon
                        sourceSize: Qt.size(72, 72)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                    }
                    Icon {
                        anchors.centerIn: parent
                        visible: row.icon === ""
                        text: row.flathub ? "apps" : "deployed_code"
                        size: 20
                        color: row.flathub ? "#7fb3f5" : "#8fb1e6"
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    RowLayout {
                        spacing: 6
                        Label {
                            Layout.maximumWidth: list.width - 260
                            elide: Text.ElideRight
                            text: row.modelData.name
                            font.weight: Font.DemiBold
                        }
                        Rectangle {
                            implicitWidth: srcLabel.implicitWidth + 10
                            implicitHeight: 16
                            radius: 5
                            color: Qt.alpha(Theme.text, 0.08)
                            Label {
                                id: srcLabel
                                anchors.centerIn: parent
                                text: row.flathub ? "Flathub" : "Fedora"
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                color: Theme.subtext
                            }
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: row.modelData.summary
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        color: Theme.subtext
                    }
                }

                Label {
                    visible: row.modelData.installed
                    text: "Installed"
                    font.pixelSize: 11
                    color: Theme.accent2
                }
                BarButton {
                    visible: !row.modelData.installed
                    implicitHeight: 28
                    color: Qt.alpha(Theme.accent, 0.18)
                    onClicked: {
                        Store.install(row.modelData);
                        ShellState.openPanel = "";
                    }
                    Icon { text: "download"; size: 15; color: Theme.accent }
                    Label { text: "Install"; font.pixelSize: 11; color: Theme.accent }
                }
            }
        }

        ColumnLayout {
            anchors.centerIn: parent
            visible: root.loading || (root.results.length === 0 && root.query.trim() !== "")
            spacing: 6
            Icon {
                Layout.alignment: Qt.AlignHCenter
                text: root.loading ? "progress_activity" : "search_off"
                size: 32
                color: Theme.subtext
                RotationAnimation on rotation {
                    running: root.loading
                    from: 0
                    to: 360
                    duration: 900
                    loops: Animation.Infinite
                }
            }
            Label {
                Layout.alignment: Qt.AlignHCenter
                text: root.loading ? "Loading the package list…" : "No packages match “" + root.query + "”"
                color: Theme.subtext
            }
        }
    }
}
