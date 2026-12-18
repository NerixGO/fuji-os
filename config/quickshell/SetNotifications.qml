import QtQuick
import QtQuick.Layouts
import Quickshell

// Fuji Settings → Notifications
ColumnLayout {
    id: page
    spacing: 22

    // Apps that sent notifications (current list) plus ones already muted
    readonly property var apps: {
        const names = Notifs.items.map(it => it.n.appName).filter(n => n);
        return [...new Set(names.concat(Settings.notifications.muted || []))].sort();
    }
    function setMuted(app, on) {
        const m = (Settings.notifications.muted || []).filter(a => a !== app);
        if (on)
            m.push(app);
        Settings.notifications.muted = m;
        Settings.save();
    }

    SSection {
        title: "Pop-ups"
        resetGroup: "notifications"
        resetKeys: ["position", "timeout", "maxVisible", "criticalStay"]
        SSwitch {
            divider: false
            icon: "do_not_disturb_on"
            title: "Do not disturb"
            subtitle: "No pop-ups (urgent ones still show); everything still lands in the bell's list"
            checked: Notifs.dnd
            onToggled: v => Notifs.setDnd(v)
        }
        SChoice {
            icon: "picture_in_picture"
            title: "Position"
            options: [{ value: "top-right", label: "Top right" }, { value: "top-center", label: "Top" }, { value: "top-left", label: "Top left" }, { value: "bottom-right", label: "Bottom right" }, { value: "bottom-left", label: "Bottom left" }]
            selected: Settings.notifications.position
            onPicked: v => { Settings.notifications.position = v; Settings.save(); }
        }
        SChoice {
            icon: "timer"
            title: "Stay on screen for"
            options: [3, 5, 8, 12, 20].map(n => ({ value: n, label: n + " s" }))
            selected: Settings.notifications.timeout
            onPicked: v => { Settings.notifications.timeout = v; Settings.save(); }
        }
        SChoice {
            icon: "stacks"
            title: "At most on screen"
            options: [1, 2, 3, 4, 6].map(n => ({ value: n, label: String(n) }))
            selected: Settings.notifications.maxVisible
            onPicked: v => { Settings.notifications.maxVisible = v; Settings.save(); }
        }
        SSwitch {
            icon: "priority_high"
            title: "Urgent ones stay until closed"
            subtitle: "Low battery, failed recordings…"
            checked: Settings.notifications.criticalStay
            onToggled: v => { Settings.notifications.criticalStay = v; Settings.save(); }
        }
        SRow {
            icon: "notifications_active"
            title: "Try it"
            SButton { text: "Send a test notification"; onClicked: Quickshell.execDetached(["notify-send", "-a", "Fuji", "Hello from Fuji", "This is how notifications look."]) }
        }
    }

    SSection {
        title: "Apps"
        hint: page.apps.length ? "mute an app to hide its pop-ups" : "apps show up here after they send a notification"
        resetGroup: "notifications"
        resetKeys: ["muted"]
        SRow {
            visible: page.apps.length === 0
            divider: false
            icon: "notifications_off"
            title: "No apps yet"
            subtitle: "Once an app sends a notification, you can mute its pop-ups here"
        }
        Repeater {
            model: page.apps
            SSwitch {
                required property string modelData
                required property int index
                divider: index > 0
                icon: "apps"
                title: modelData
                subtitle: checked ? "Pop-ups on" : "Muted: only in the bell's list"
                checked: !(Settings.notifications.muted || []).includes(modelData)
                onToggled: v => page.setMuted(modelData, !v)
            }
        }
    }

    SSection {
        title: "History"
        SRow {
            divider: false
            icon: "clear_all"
            title: "Notifications in the list"
            subtitle: Notifs.items.length + (Notifs.items.length === 1 ? " notification" : " notifications")
            SButton { text: "Clear all"; enabled: Notifs.items.length > 0; onClicked: Notifs.clearAll() }
        }
    }
}
