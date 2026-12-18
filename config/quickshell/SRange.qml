import QtQuick
import QtQuick.Layouts

// Fuji Settings: slider row with a readout; value in [from, to], rounded to `step`
SRow {
    id: rg
    property real value: 0
    property real from: 0
    property real to: 1
    property real step: 1
    property string unit: ""
    property int decimals: 0
    property bool percent: false // show 0..1 as 0–100 %
    property string prefix: ""   // e.g. "×"
    signal changed(real value)

    Slider {
        Layout.fillWidth: false
        implicitWidth: 220
        value: (rg.value - rg.from) / (rg.to - rg.from)
        onMoved: v => {
            const raw = rg.from + v * (rg.to - rg.from);
            const snapped = Math.round(raw / rg.step) * rg.step;
            rg.changed(Number(snapped.toFixed(4)));
        }
    }
    Label {
        Layout.preferredWidth: 58
        horizontalAlignment: Text.AlignRight
        text: rg.percent ? Math.round(rg.value * 100) + " %" : rg.prefix + rg.value.toFixed(rg.decimals) + rg.unit
        color: Theme.subtext
        font.features: { "tnum": 1 }
    }
}
