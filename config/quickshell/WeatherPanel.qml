import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes

// Weather (inside the calendar):
//   sky card: now, today's high / low, what the next hours bring
//   the week: click a day → its hours in the chart (hover the chart for any hour)
//   details: wind, humidity, UV, air quality, sun, pressure (now for today, the day's for others)
ColumnLayout {
    id: root

    property bool active: false
    property bool choosing: false
    property int day: 0 // selected day of the week strip

    readonly property var today: Weather.daily.length > 0 ? Weather.daily[0] : null
    readonly property var picked: Weather.daily.length > day ? Weather.daily[day] : null
    // The chart's hours: today from now (24 h), other days 0:00–23:00
    readonly property var chartHours: {
        if (!picked)
            return [];
        if (day === 0) {
            const from = new Date(Date.now() - 3600000);
            return Weather.hours.filter(h => new Date(h.time) >= from).slice(0, 24);
        }
        return Weather.hours.filter(h => h.date === picked.date);
    }

    Layout.fillWidth: true
    spacing: 10

    onActiveChanged: {
        if (active) {
            choosing = Weather.location === null;
            day = 0;
            Weather.refresh();
        }
    }
    onChoosingChanged: {
        search.text = "";
        Weather.results = [];
        if (choosing)
            search.forceActiveFocus();
    }

    // ================= Location search =================
    ColumnLayout {
        visible: root.choosing
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Icon { text: "location_on"; size: 18; color: Theme.accent }
            Label { Layout.fillWidth: true; text: "Where are you?"; font.pixelSize: 15; font.weight: Font.Bold }
            BarButton {
                visible: Weather.location !== null
                implicitHeight: 30
                radius: 15
                onClicked: root.choosing = false
                Icon { text: "close"; size: 15; color: Theme.subtext }
                Label { text: "Cancel"; font.pixelSize: 11; color: Theme.subtext }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 40
            radius: 20
            color: Theme.card
            border.color: search.activeFocus ? Qt.alpha(Theme.accent, 0.6) : Theme.cardBorder
            border.width: 1
            RowLayout {
                anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                spacing: 8
                Icon { text: "search"; size: 17; color: Theme.subtext }
                TextInput {
                    id: search
                    Layout.fillWidth: true
                    font.family: Theme.font
                    font.pixelSize: 13
                    color: Theme.text
                    clip: true
                    onTextChanged: searchDelay.restart()
                    onAccepted: if (Weather.results.length > 0) {
                        const place = Weather.results[0];
                        root.choosing = false;
                        Weather.setLocation(place);
                    }
                    Keys.onEscapePressed: root.choosing = Weather.location === null
                    Label {
                        visible: search.text === ""
                        text: "Search a city or town…"
                        color: Theme.subtext
                        font.pixelSize: 13
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
            Timer {
                id: searchDelay
                interval: 300
                onTriggered: Weather.search(search.text)
            }
        }
        Repeater {
            model: root.choosing ? Weather.results : []
            delegate: PanelRow {
                required property var modelData
                icon: "location_on"
                title: modelData.name
                subtitle: [modelData.region, modelData.country].filter(s => s).join(", ")
                onClicked: {
                    const place = modelData;
                    root.choosing = false;
                    Weather.setLocation(place);
                }
            }
        }
    }

    Label {
        visible: !root.choosing && Weather.current === null && Weather.location !== null
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: 60
        text: Weather.error !== "" ? Weather.error : "Loading the weather…"
        color: Weather.error !== "" ? Theme.red : Theme.subtext
        font.pixelSize: 12
    }

    // ================= Sky card =================
    Rectangle {
        id: hero
        visible: !root.choosing && Weather.current !== null
        readonly property var colors: Weather.current ? Weather.sky(Weather.current.code, Weather.current.isDay) : ["#333333", "#222222"]
        readonly property string outlook: Weather.hours.length ? Weather.outlook() : ""
        Layout.fillWidth: true
        implicitHeight: 104
        radius: 18
        border.width: 1
        border.color: Qt.alpha(colors[0], 0.5)
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(hero.colors[0], 0.55) }
            GradientStop { position: 1; color: Qt.alpha(hero.colors[1], 0.22) }
        }
        clip: true

        Icon { // big faint icon in the corner
            anchors { right: parent.right; rightMargin: -18; verticalCenter: parent.verticalCenter }
            text: Weather.current ? Weather.icon(Weather.current.code, Weather.current.isDay) : ""
            size: 150
            fill: true
            color: Qt.rgba(1, 1, 1, 0.06)
        }

        RowLayout {
            anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
            spacing: 16

            Icon {
                text: Weather.current ? Weather.icon(Weather.current.code, Weather.current.isDay) : ""
                size: 56
                fill: true
                color: Weather.current ? Weather.color(Weather.current.code, Weather.current.isDay) : Theme.text
            }
            Label {
                text: Weather.current ? Math.round(Weather.current.temp) + "°" : ""
                font.pixelSize: 50
                font.weight: Font.Bold
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Label { text: Weather.current ? Weather.describe(Weather.current.code) : ""; font.pixelSize: 17; font.weight: Font.Bold }
                Label {
                    text: Weather.current ? "Feels like " + Math.round(Weather.current.feels) + "°" + (root.today ? "   ↑ " + Math.round(root.today.max) + "°   ↓ " + Math.round(root.today.min) + "°" : "") : ""
                    font.pixelSize: 12
                    color: Qt.rgba(1, 1, 1, 0.8)
                }
            }
            ColumnLayout { // what's coming
                Layout.maximumWidth: 260
                spacing: 5
                Rectangle {
                    Layout.alignment: Qt.AlignRight
                    implicitWidth: outlookRow.implicitWidth + 22
                    implicitHeight: 32
                    radius: 16
                    color: Qt.rgba(0, 0, 0, 0.22)
                    RowLayout {
                        id: outlookRow
                        anchors.centerIn: parent
                        spacing: 6
                        Icon { text: hero.outlook.startsWith("Dry") ? "check_circle" : "umbrella"; size: 16; color: hero.outlook.startsWith("Dry") ? "#a6e3a1" : "#89b4fa" }
                        Label {
                            Layout.maximumWidth: 210
                            elide: Text.ElideRight
                            text: hero.outlook
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }
                }
                Label {
                    Layout.alignment: Qt.AlignRight
                    text: "Data: Open-Meteo"
                    font.pixelSize: 10
                    color: Qt.rgba(1, 1, 1, 0.45)
                }
            }
        }
    }

    // ================= The week (click a day) =================
    RowLayout {
        visible: !root.choosing && Weather.current !== null
        Layout.fillWidth: true
        spacing: 8
        Repeater {
            model: Weather.daily
            delegate: Rectangle {
                id: dayCard
                required property var modelData
                required property int index
                readonly property bool chosen: root.day === index
                readonly property real weekMin: Math.min(...Weather.daily.map(d => d.min))
                readonly property real weekMax: Math.max(...Weather.daily.map(d => d.max))
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 112
                radius: 16
                color: chosen ? Qt.alpha(Theme.accent, 0.14) : dayArea.containsMouse ? Theme.hover : Theme.card
                border.width: 1
                border.color: chosen ? Qt.alpha(Theme.accent, 0.65) : Theme.cardBorder
                Behavior on color { ColorAnimation { duration: 120 } }
                MouseArea { id: dayArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.day = dayCard.index }

                ColumnLayout {
                    anchors { fill: parent; topMargin: 10; bottomMargin: 10; leftMargin: 10; rightMargin: 10 }
                    spacing: 0
                    Label { // day
                        Layout.alignment: Qt.AlignHCenter
                        text: dayCard.index === 0 ? "Today" : Qt.formatDate(new Date(dayCard.modelData.date + "T12:00:00"), "ddd d")
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: dayCard.chosen ? Theme.accent : Theme.text
                    }
                    Item { Layout.fillHeight: true }
                    Icon {
                        Layout.alignment: Qt.AlignHCenter
                        text: Weather.icon(dayCard.modelData.code, true)
                        size: 26
                        fill: true
                        color: Weather.color(dayCard.modelData.code, true)
                    }
                    Item { Layout.fillHeight: true }
                    RowLayout { // high · low
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 6
                        Label { text: Math.round(dayCard.modelData.max) + "°"; font.pixelSize: 13; font.weight: Font.Bold }
                        Label { text: Math.round(dayCard.modelData.min) + "°"; font.pixelSize: 13; color: Theme.subtext }
                    }
                    Item { // where the day sits in the week's temperatures
                        Layout.fillWidth: true
                        Layout.topMargin: 5
                        implicitHeight: 4
                        Rectangle { anchors.fill: parent; radius: 2; color: Qt.rgba(1, 1, 1, 0.08) }
                        Rectangle {
                            readonly property real span: Math.max(1, dayCard.weekMax - dayCard.weekMin)
                            x: parent.width * (dayCard.modelData.min - dayCard.weekMin) / span
                            width: Math.max(6, parent.width * (dayCard.modelData.max - dayCard.modelData.min) / span)
                            height: parent.height
                            radius: 2
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "#89b4fa" }
                                GradientStop { position: 1; color: Theme.yellow }
                            }
                        }
                    }
                    RowLayout { // rain (a dash when it stays dry)
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 6
                        spacing: 3
                        Icon { text: "water_drop"; size: 12; fill: true; color: dayCard.modelData.rain >= 10 ? "#89b4fa" : Qt.alpha(Theme.subtext, 0.5) }
                        Label {
                            text: dayCard.modelData.rain >= 10 ? dayCard.modelData.rain + "%" : "—"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: dayCard.modelData.rain >= 10 ? "#89b4fa" : Qt.alpha(Theme.subtext, 0.6)
                        }
                    }
                }
            }
        }
    }

    // ================= Hour by hour =================
    Rectangle {
        visible: !root.choosing && Weather.current !== null && root.chartHours.length > 1
        Layout.fillWidth: true
        implicitHeight: 150
        radius: Theme.cardRadius
        color: Theme.card
        border.width: 1
        border.color: Theme.cardBorder

        RowLayout {
            id: chartHead
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 8
            Label {
                text: root.day === 0 || !root.picked ? "Next 24 hours" : Qt.formatDate(new Date(root.picked.date + "T12:00:00"), "dddd d MMMM")
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            Item { Layout.fillWidth: true }
            Label { // the hovered hour
                visible: chart.hover >= 0
                text: {
                    const h = root.chartHours[chart.hover];
                    return h ? h.time.slice(11, 16) + "   " + Math.round(h.temp) + "° (feels " + Math.round(h.feels) + "°)   💧 " + h.rain + "%" + (h.mm > 0 ? " · " + h.mm.toFixed(Weather.imperial ? 2 : 1) + (Weather.imperial ? " in" : " mm") : "") + "   🌬 " + Math.round(h.wind) + " " + Weather.windUnit : "";
                }
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
            RowLayout { // or the legend
                visible: chart.hover < 0
                spacing: 10
                RowLayout { spacing: 4; Rectangle { implicitWidth: 12; implicitHeight: 3; radius: 1.5; color: Theme.accent } Label { text: "Temperature"; font.pixelSize: 10; color: Theme.subtext } }
                RowLayout { spacing: 4; Rectangle { implicitWidth: 8; implicitHeight: 8; radius: 2; color: Qt.alpha("#89b4fa", 0.6) } Label { text: "Chance of rain"; font.pixelSize: 10; color: Theme.subtext } }
            }
        }

        Item {
            id: chart
            anchors { left: parent.left; right: parent.right; top: chartHead.bottom; bottom: parent.bottom; leftMargin: 8; rightMargin: 8; topMargin: 4; bottomMargin: 6 }

            property int hover: -1
            readonly property var hrs: root.chartHours
            readonly property real lo: hrs.length ? Math.min(...hrs.map(h => h.temp)) : 0
            readonly property real hi: hrs.length ? Math.max(...hrs.map(h => h.temp)) : 1
            readonly property real step: width / Math.max(1, hrs.length)
            readonly property real lineTop: 18 // room for the labels above the line
            readonly property real lineH: 40   // the temperature line's height range
            readonly property real base: height - 20 // rain bars stand on this line; times under it
            function px(i) { return step * i + step / 2; }
            function py(t) { return lineTop + (1 - (t - lo) / Math.max(1, hi - lo)) * lineH; }

            // rain chance bars
            Repeater {
                model: chart.hrs
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    visible: modelData.rain > 0
                    x: chart.px(index) - width / 2
                    width: Math.max(4, chart.step - 6)
                    height: (chart.base - chart.lineTop - chart.lineH - 26) * modelData.rain / 100 + 2
                    y: chart.base - height
                    radius: 3
                    color: Qt.alpha("#89b4fa", chart.hover === index ? 0.8 : 0.45)
                }
            }
            // area under the line + the line
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: 0
                    strokeColor: "transparent"
                    fillGradient: LinearGradient {
                        x1: 0; y1: chart.lineTop
                        x2: 0; y2: chart.base
                        GradientStop { position: 0; color: Qt.alpha(Theme.accent, 0.28) }
                        GradientStop { position: 1; color: Qt.alpha(Theme.accent, 0) }
                    }
                    startX: chart.px(0)
                    startY: chart.base
                    PathPolyline {
                        path: chart.hrs.length ? [Qt.point(chart.px(0), chart.base)].concat(chart.hrs.map((h, i) => Qt.point(chart.px(i), chart.py(h.temp))))
                            .concat([Qt.point(chart.px(chart.hrs.length - 1), chart.base)]) : []
                    }
                }
                ShapePath {
                    strokeWidth: 2.5
                    strokeColor: Theme.accent
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: chart.px(0)
                    startY: chart.hrs.length ? chart.py(chart.hrs[0].temp) : 0
                    PathPolyline { path: chart.hrs.map((h, i) => Qt.point(chart.px(i), chart.py(h.temp))) }
                }
            }
            Rectangle { // baseline
                y: chart.base
                width: chart.width
                height: 1
                color: Theme.border
            }
            // labels: every 3rd hour (and the hovered one)
            Repeater {
                model: chart.hrs
                delegate: Item {
                    id: pt
                    required property var modelData
                    required property int index
                    readonly property bool hovered: chart.hover === index
                    readonly property bool shown: index % 3 === 0 || hovered
                    x: chart.px(index) - chart.step / 2
                    width: chart.step
                    height: chart.height

                    Rectangle { // hover line
                        visible: pt.hovered
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: chart.lineTop - 4
                        width: 1
                        height: chart.base - chart.lineTop + 4
                        color: Qt.alpha(Theme.text, 0.25)
                    }
                    Label {
                        visible: pt.shown && (chart.hover < 0 || pt.hovered || Math.abs(chart.hover - pt.index) > 1)
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: chart.py(pt.modelData.temp) - 17
                        text: Math.round(pt.modelData.temp) + "°"
                        font.pixelSize: 11
                        font.weight: pt.hovered || (root.day === 0 && pt.index === 0) ? Font.Bold : Font.DemiBold
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: chart.py(pt.modelData.temp) - height / 2
                        width: pt.hovered ? 9 : pt.shown ? 6 : 0
                        height: width
                        radius: width / 2
                        color: pt.hovered ? Theme.accent2 : Theme.accent
                        border.width: pt.hovered ? 2 : 0
                        border.color: Theme.text
                    }
                    Icon {
                        visible: pt.shown
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: chart.base - 22
                        text: Weather.icon(pt.modelData.code, pt.modelData.isDay)
                        size: 16
                        fill: true
                        color: Weather.color(pt.modelData.code, pt.modelData.isDay)
                    }
                    Label {
                        visible: pt.shown
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: chart.base + 4
                        text: root.day === 0 && pt.index === 0 ? "Now" : pt.modelData.time.slice(11, 16)
                        font.pixelSize: 10
                        font.weight: pt.hovered ? Font.Bold : Font.Normal
                        color: pt.hovered ? Theme.text : Theme.subtext
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onPositionChanged: mouse => chart.hover = Math.max(0, Math.min(chart.hrs.length - 1, Math.floor(mouse.x / chart.step)))
                onExited: chart.hover = -1
            }
        }
    }

    // ================= Details =================
    RowLayout {
        id: details
        visible: !root.choosing && Weather.current !== null
        Layout.fillWidth: true
        spacing: 6
        readonly property var c: Weather.current
        readonly property var d: root.picked
        readonly property bool now: root.day === 0

        Tile {
            icon: "navigation"
            iconRotation: ((details.now && details.c ? details.c.windDir : details.d ? details.d.windDir : 0) + 180) % 360 // where it blows to
            label: details.now ? "Wind" : "Wind max"
            value: details.now && details.c ? Math.round(details.c.wind) + " " + Weather.windUnit : details.d ? Math.round(details.d.windMax) + " " + Weather.windUnit : ""
            sub: details.now && details.c ? "from " + Weather.windName(details.c.windDir) + " · gusts " + Math.round(details.c.gusts) : details.d ? "from " + Weather.windName(details.d.windDir) : ""
        }
        Tile {
            icon: details.now ? "humidity_percentage" : "water_drop"
            label: details.now ? "Humidity" : "Rain"
            value: details.now && details.c ? details.c.humidity + "%" : details.d ? details.d.sum.toFixed(Weather.imperial ? 2 : 1) + (Weather.imperial ? " in" : " mm") : ""
            sub: details.now && details.c ? "clouds " + details.c.clouds + "%" : details.d ? details.d.rain + "% chance" : ""
            bar: details.now && details.c ? details.c.humidity / 100 : details.d ? details.d.rain / 100 : 0
            barColor: "#89b4fa"
        }
        Tile {
            readonly property real uv: details.now && details.c ? details.c.uv : details.d ? details.d.uv : 0
            icon: "light_mode"
            label: details.now ? "UV now" : "UV max"
            value: (Math.round(uv * 10) / 10) + ""
            sub: Weather.uvLevel(uv)
            bar: Math.min(1, uv / 11)
            barColor: Weather.uvColor(uv)
        }
        Tile {
            visible: details.now && Weather.aqi !== null
            icon: "aq"
            label: "Air quality"
            value: Weather.aqi ? Weather.aqi.value + "" : ""
            sub: Weather.aqi ? Weather.aqiLevel(Weather.aqi.value) : ""
            bar: Weather.aqi ? Math.min(1, Weather.aqi.value / 100) : 0
            barColor: Weather.aqi ? Weather.aqiColor(Weather.aqi.value) : Theme.accent
        }
        Tile {
            icon: "wb_twilight"
            label: "Sun"
            value: details.d ? details.d.sunrise + "–" + details.d.sunset : ""
            sub: {
                if (!details.d)
                    return "";
                const a = details.d.sunrise.split(":").map(Number), b = details.d.sunset.split(":").map(Number);
                const len = (b[0] * 60 + b[1]) - (a[0] * 60 + a[1]);
                return Math.floor(len / 60) + "h " + len % 60 + "m daylight";
            }
            // today: how far through the day the sun is
            bar: {
                if (!details.now || !details.d)
                    return -1;
                const a = details.d.sunrise.split(":").map(Number), b = details.d.sunset.split(":").map(Number);
                const n = new Date(), t = n.getHours() * 60 + n.getMinutes();
                return Math.max(0, Math.min(1, (t - (a[0] * 60 + a[1])) / ((b[0] * 60 + b[1]) - (a[0] * 60 + a[1]))));
            }
            barColor: Theme.yellow
        }
        Tile {
            visible: details.now
            icon: "speed"
            label: "Pressure"
            value: details.c ? Math.round(details.c.pressure) + " hPa" : ""
            sub: details.c ? "visibility " + (Weather.imperial ? Math.round(details.c.visibility / 1609) + " mi" : (details.c.visibility >= 10000 ? Math.round(details.c.visibility / 1000) : (details.c.visibility / 1000).toFixed(1)) + " km") : ""
        }
        Tile {
            visible: !details.now
            icon: "thermostat"
            label: "Temperature"
            value: details.d ? Math.round(details.d.max) + "° / " + Math.round(details.d.min) + "°" : ""
            sub: details.d ? Weather.describe(details.d.code) : ""
        }
    }

    Item { Layout.fillHeight: true }

    // A detail: icon + label, the value, a line under it, an optional level bar
    component Tile: Rectangle {
        id: tile
        property string icon
        property real iconRotation: 0
        property string label
        property string value
        property string sub
        property real bar: -1 // 0..1, or -1 for none
        property color barColor: Theme.accent
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 86
        radius: Theme.cardRadius
        color: Theme.card
        border.width: 1
        border.color: Theme.cardBorder
        ColumnLayout {
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
            spacing: 2
            RowLayout {
                spacing: 5
                Icon { text: tile.icon; size: 14; color: Theme.accent; rotation: tile.iconRotation }
                Label { text: tile.label; font.pixelSize: 10; color: Theme.subtext }
            }
            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: tile.value; font.pixelSize: 14; font.weight: Font.Bold }
            Label { Layout.fillWidth: true; elide: Text.ElideRight; text: tile.sub; font.pixelSize: 10; color: Theme.subtext }
        }
        Rectangle { // level bar
            visible: tile.bar >= 0
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 10 }
            height: 4
            radius: 2
            color: Qt.rgba(1, 1, 1, 0.08)
            Rectangle {
                width: Math.max(4, parent.width * tile.bar)
                height: parent.height
                radius: 2
                color: tile.barColor
            }
        }
    }
}
