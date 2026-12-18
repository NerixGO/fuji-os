import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Fuji Settings → Sound: the bar's quick panel (outputs, mic, app volumes) plus sound cards,
// volume limit and step
ColumnLayout {
    id: page
    spacing: 22

    property var cards: [] // `pactl -f json list cards`

    function refresh() {
        cardsProc.running = true;
    }
    Component.onCompleted: refresh()

    Process {
        id: cardsProc
        command: ["pactl", "-f", "json", "list", "cards"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.cards = JSON.parse(this.text);
                } catch (e) {}
            }
        }
    }

    SSection {
        title: "Devices & volumes"
        hint: "same as the bar's sound panel"
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            SoundPanel {}
        }
    }

    SSection {
        title: "Volume"
        resetGroup: "sound"
        SChoice {
            divider: false
            icon: "volume_up"
            title: "Maximum volume"
            subtitle: "Above 100 % can distort, but helps with quiet videos"
            options: [{ value: 1.0, label: "100 %" }, { value: 1.25, label: "125 %" }, { value: 1.5, label: "150 %" }]
            selected: Settings.sound.volumeLimit
            onPicked: v => { Settings.sound.volumeLimit = v; Settings.save(); }
        }
        SChoice {
            icon: "stairs"
            title: "Volume key step"
            subtitle: "How much one press of the volume keys changes"
            options: [1, 2, 5, 10].map(n => ({ value: n, label: n + " %" }))
            selected: Settings.sound.volumeStep
            onPicked: v => { Settings.sound.volumeStep = v; Settings.save(); }
        }
    }

    Repeater {
        model: page.cards
        SSection {
            id: card
            required property var modelData
            readonly property var profiles: Object.keys(modelData.profiles).filter(k => modelData.profiles[k].available || k === modelData.active_profile)
            title: modelData.properties["device.description"] || modelData.name
            hint: "sound card · " + (modelData.properties["device.bus"] || modelData.driver)
            SRow {
                divider: false
                icon: "tune"
                title: "Profile"
                subtitle: "Which outputs / inputs this card offers (e.g. stereo or surround over HDMI)"
            }
            Flow {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.bottomMargin: 12
                spacing: 6
                Repeater {
                    model: card.profiles
                    SChip {
                        required property string modelData
                        text: card.modelData.profiles[modelData].description
                        active: card.modelData.active_profile === modelData
                        onClicked: {
                            Quickshell.execDetached(["pactl", "set-card-profile", card.modelData.name, modelData]);
                            refreshLater.restart();
                        }
                    }
                }
            }
        }
    }
    Timer { id: refreshLater; interval: 500; onTriggered: page.refresh() }

    SSection {
        title: "More"
        SRow {
            divider: false
            icon: "graphic_eq"
            title: "Advanced mixer"
            subtitle: "Every stream, port and device in detail"
            SButton { text: "Open pavucontrol"; onClicked: Settings.openFloating("command -v pavucontrol >/dev/null && exec pavucontrol || exec pavucontrol-qt", "900x600") }
        }
    }
}
