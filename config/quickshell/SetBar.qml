import QtQuick
import QtQuick.Layouts
import Quickshell.Services.SystemTray

// Fuji Settings → Top bar
ColumnLayout {
    id: page
    spacing: 22

    // ---- Shy bar order ----
    readonly property var shyParts: ({
        mic: { icon: "mic", name: "Dictation", about: "Speak to type; right click starts it" },
        capture: { icon: "photo_camera", name: "Screenshots & recording", about: "Right click: area screenshot" },
        agent: { icon: "auto_awesome", name: "AI usage", about: "Claude plan limits" },
        network: { icon: "wifi", name: "Network", about: "Wi-Fi, Ethernet, VPN" },
        bluetooth: { icon: "bluetooth", name: "Bluetooth", about: "Shown when there's an adapter" },
        sound: { icon: "volume_up", name: "Sound", about: "Scroll = volume, right click = mute" },
        display: { icon: "brightness_medium", name: "Displays", about: "Scroll = brightness, right click = night light" },
        battery: { icon: "battery_full", name: "Battery", about: "Right click: stay awake on / off; laptops only" },
        bell: { icon: "notifications", name: "Notifications", about: "Right click: silent mode on / off" }
    })
    // Saved order, plus any icon it doesn't mention yet (at the end)
    readonly property var order: {
        const o = (Settings.bar.shy && Settings.bar.shy.length ? Settings.bar.shy : Settings.defaults.bar.shy).filter(id => id === "|" || shyParts[id] !== undefined);
        for (const id of Object.keys(shyParts))
            if (o.indexOf(id) < 0)
                o.push(id);
        return o;
    }
    function setOrder(list) {
        Settings.bar.shy = list;
        Settings.save();
    }
    function move(i, by) {
        const o = order.slice();
        const j = i + by;
        if (j < 0 || j >= o.length)
            return;
        [o[i], o[j]] = [o[j], o[i]];
        setOrder(o);
    }
    function removeAt(i) {
        const o = order.slice();
        o.splice(i, 1);
        setOrder(o);
    }
    function isShown(id) {
        return id === "agent" ? Settings.bar.agent : (Settings.bar.shyHidden || []).indexOf(id) < 0;
    }
    function toggleShown(id) {
        if (id === "agent") {
            Settings.bar.agent = !Settings.bar.agent;
        } else {
            const h = (Settings.bar.shyHidden || []).slice();
            const k = h.indexOf(id);
            if (k >= 0)
                h.splice(k, 1);
            else
                h.push(id);
            Settings.bar.shyHidden = h;
        }
        Settings.save();
    }

    SSection {
        title: "Clock"
        resetGroup: "bar"
        resetKeys: ["seconds", "clock24", "date"]
        SSwitch { divider: false; icon: "schedule"; title: "Show seconds"; checked: Settings.bar.seconds; onToggled: v => { Settings.bar.seconds = v; Settings.save(); } }
        SSwitch { icon: "history_toggle_off"; title: "24-hour clock"; subtitle: "Off: 3:45 PM"; checked: Settings.bar.clock24; onToggled: v => { Settings.bar.clock24 = v; Settings.save(); } }
        SSwitch { icon: "calendar_today"; title: "Show the date"; checked: Settings.bar.date; onToggled: v => { Settings.bar.date = v; Settings.save(); } }
    }

    SSection {
        title: "Shy bar"
        hint: "the status icons that hop out on hover"
        resetGroup: "bar"
        resetKeys: ["autoHideStatus", "agent", "shy", "shyHidden"]
        SSwitch { divider: false; icon: "visibility_off"; title: "Hide until hovered"; subtitle: "They hop out one by one when the cursor reaches the bar, and stay while one of their panels is open"; checked: Settings.bar.autoHideStatus; onToggled: v => { Settings.bar.autoHideStatus = v; Settings.save(); } }

        // Order: ↑ ↓ to move, the eye to show / hide, dividers between groups
        Repeater {
            model: page.order
            delegate: SRow {
                id: shyRow
                required property string modelData
                required property int index
                readonly property bool isDivider: modelData === "|"
                readonly property var meta: page.shyParts[modelData] || { icon: "more_vert", name: "Divider", about: "" }
                readonly property bool shownNow: isDivider || page.isShown(modelData)
                icon: meta.icon
                title: meta.name
                subtitle: isDivider ? "A thin line between groups" : shownNow ? meta.about : "Hidden"
                opacity: shownNow ? 1 : 0.5

                RowLayout {
                    spacing: 4
                    BarButton {
                        implicitWidth: 30
                        implicitHeight: 30
                        radius: 15
                        enabled: shyRow.index > 0
                        onClicked: page.move(shyRow.index, -1)
                        Icon { text: "arrow_upward"; size: 16; color: Theme.text }
                    }
                    BarButton {
                        implicitWidth: 30
                        implicitHeight: 30
                        radius: 15
                        enabled: shyRow.index < page.order.length - 1
                        onClicked: page.move(shyRow.index, 1)
                        Icon { text: "arrow_downward"; size: 16; color: Theme.text }
                    }
                    BarButton {
                        implicitWidth: 30
                        implicitHeight: 30
                        radius: 15
                        onClicked: shyRow.isDivider ? page.removeAt(shyRow.index) : page.toggleShown(shyRow.modelData)
                        Icon {
                            text: shyRow.isDivider ? "close" : shyRow.shownNow ? "visibility" : "visibility_off"
                            size: 16
                            color: shyRow.isDivider ? Theme.subtext : shyRow.shownNow ? Theme.accent : Theme.subtext
                        }
                    }
                }
            }
        }
        SRow {
            icon: "add"
            title: "Add a divider"
            subtitle: "It goes at the end; move it with the arrows"
            SButton { text: "Add"; onClicked: page.setOrder(page.order.concat(["|"])) }
        }
    }

    SSection {
        title: "Modules"
        resetGroup: "bar"
        resetKeys: ["windowTitle", "media", "weather", "tray"]
        SSwitch { divider: false; icon: "web_asset"; title: "Focused window title"; subtitle: "Shrinks to just the icon when space is short"; checked: Settings.bar.windowTitle; onToggled: v => { Settings.bar.windowTitle = v; Settings.save(); } }
        SSwitch { icon: "music_note"; title: "Media player"; subtitle: "Song and controls in the middle; right click it for music, radio and search"; checked: Settings.bar.media; onToggled: v => { Settings.bar.media = v; Settings.save(); } }
        SSwitch { visible: Settings.weather.enabled; icon: "partly_cloudy_day"; title: "Weather"; subtitle: "Units and your town: Fuji Settings → Weather"; checked: Settings.bar.weather; onToggled: v => { Settings.bar.weather = v; Settings.save(); } }
        SSwitch {
            icon: "widgets"
            title: "System tray"
            subtitle: "Small icons of apps that keep running in the background — Discord, Steam, Telegram, OBS… Left click opens the app, right click its menu. It only shows up while such an app is running"
                + (SystemTray.items.values.length ? " (now: " + SystemTray.items.values.map(i => i.title || i.id).join(", ") + ")" : " (none running right now)")
            checked: Settings.bar.tray
            onToggled: v => { Settings.bar.tray = v; Settings.save(); }
        }
    }
}
