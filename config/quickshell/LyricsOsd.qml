import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Lyrics as subtitles at the bottom of the screen, like the player's lyrics: the current line
// big, the next one smaller under it; when the song moves on, the lines slide up (the next one
// grows into place, the old one fades away) and the card's width glides to the new text.
// While a song with synced lyrics plays and "Show as subtitles" is on; it never takes clicks.
PanelWindow {
    id: osd

    readonly property bool showing: Lyrics.onScreen && Lyrics.synced && Lyrics.player !== null && Lyrics.player.isPlaying && Lyrics.current !== ""
    readonly property int rowHeight: 34

    screen: {
        const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        return Quickshell.screens.find(s => s.name === name) || null;
    }
    visible: showing || card.opacity > 0
    anchors.bottom: true
    margins.bottom: 48
    // a fixed size (the card inside moves, not the window: resizing the window each line jumped)
    implicitWidth: 1120
    implicitHeight: rowHeight * 2 + 40
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    TextMetrics { id: nowWidth; font.family: Theme.font; font.pixelSize: 22; font.weight: Font.DemiBold; text: Lyrics.current }
    TextMetrics { id: nextWidth; font.family: Theme.font; font.pixelSize: 22; text: Lyrics.next }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.max(260, Math.min(1080, Math.max(nowWidth.width, nextWidth.width * 0.68) + 56))
        height: osd.rowHeight * 2 + 18
        radius: 20
        color: Qt.rgba(0.05, 0.05, 0.08, 0.72)
        opacity: osd.showing ? 1 : 0
        clip: true
        Behavior on opacity { NumberAnimation { duration: 260 } }
        Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

        ListView {
            id: lines
            anchors { fill: parent; topMargin: 9; bottomMargin: 9; leftMargin: 20; rightMargin: 20 }
            interactive: false
            clip: true
            model: Lyrics.lines
            // the current line at the top of the view; changing it slides the lines up
            currentIndex: Math.max(0, Lyrics.index)
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: 0
            preferredHighlightEnd: osd.rowHeight
            highlightMoveDuration: 420
            highlightMoveVelocity: -1
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property int place: index - lines.currentIndex // 0 = now, 1 = next, <0 = gone
                width: lines.width
                height: osd.rowHeight
                Text {
                    anchors.centerIn: parent
                    width: parent.width / scale
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: row.modelData.text || "♪"
                    font.family: Theme.font
                    font.pixelSize: 22
                    font.weight: row.place === 0 ? Font.DemiBold : Font.Normal
                    color: "white"
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.45)
                    scale: row.place === 0 ? 1 : 0.68
                    opacity: row.place === 0 ? 1 : row.place === 1 ? 0.5 : 0
                    Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 380 } }
                }
            }
        }
    }
}
