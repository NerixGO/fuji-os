import QtQuick
import QtQuick.Layouts

// Small uppercase heading between panel sections
Label {
    Layout.topMargin: 6
    Layout.leftMargin: 2
    font.pixelSize: 9
    font.weight: Font.Bold
    font.letterSpacing: 1.3
    font.capitalization: Font.AllUppercase
    color: Theme.subtext
}
