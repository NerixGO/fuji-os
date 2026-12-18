pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// Notification service: keeps every notification until you clear it, shows pop-ups unless
// Do Not Disturb is on (critical ones still pop up), and counts the unread ones for the bell.
Singleton {
    id: root

    property var items: []   // [{ n: Notification, time: Date }], newest first
    property var popups: []  // notifications currently shown as pop-ups
    property int unread: 0
    property bool dnd: false

    // The sending app's icon (ignoring any picture the notification carries): the icon it names,
    // else its desktop entry's icon (by entry / app name, "Test: Telegram" → Telegram), else generic
    function iconOfApp(n) {
        const src = n.appIcon;
        if (src.startsWith("/"))
            return "file://" + src;
        if (src.includes("://"))
            return src;
        const direct = src !== "" ? Quickshell.iconPath(src, true) : "";
        if (direct)
            return direct;
        for (const name of [n.desktopEntry, src, n.appName, n.appName.replace(/^.*:\s*/, "")]) {
            if (!name)
                continue;
            const e = DesktopEntries.heuristicLookup(name);
            const icon = e ? Quickshell.iconPath(e.icon, true) : "";
            if (icon)
                return icon;
        }
        return Quickshell.iconPath("application-x-executable");
    }

    // Grouped by app for the panel: [{ app, items: [{ n, time }] }], newest group first
    readonly property var groups: {
        const out = [];
        for (const it of items) {
            const app = it.n.appName || "Other";
            let g = out.find(g => g.app === app);
            if (!g) {
                g = { app: app, items: [] };
                out.push(g);
            }
            g.items.push(it);
        }
        return out;
    }

    function clearApp(app) {
        for (const it of items.filter(it => (it.n.appName || "Other") === app))
            dismiss(it.n);
    }

    function iconOf(n) {
        const src = n.image !== "" ? n.image : n.appIcon;
        if (src === "")
            return Apps.icon(n.desktopEntry || n.appName.toLowerCase());
        return src.startsWith("/") ? "file://" + src : src.includes("://") ? src : Apps.icon(src);
    }

    function timeText(date) {
        const mins = Math.floor((Date.now() - date.getTime()) / 60000);
        if (mins < 1)
            return "now";
        if (mins < 60)
            return mins + " min ago";
        return new Date().toDateString() === date.toDateString() ? Qt.formatTime(date, "HH:mm") : Qt.formatDateTime(date, "d MMM HH:mm");
    }

    function dismiss(n) {
        hidePopup(n);
        items = items.filter(it => it.n !== n);
        try {
            n.dismiss();
        } catch (e) {} // already gone (e.g. after a config reload)
    }

    function hidePopup(n) {
        popups = popups.filter(p => p !== n);
    }

    function clearAll() {
        for (const it of items.slice()) {
            try {
                it.n.dismiss();
            } catch (e) {}
        }
        items = [];
        popups = [];
        unread = 0;
    }

    function setDnd(on) {
        dnd = on;
        dndFile.setText(on ? "1\n" : "0\n");
        if (on)
            popups = popups.filter(p => p.urgency === NotificationUrgency.Critical);
    }

    // Seen: the notification panel was opened
    function markRead() {
        unread = 0;
    }

    NotificationServer {
        keepOnReload: true
        persistenceSupported: true
        actionsSupported: true
        inlineReplySupported: true
        imageSupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true

        onNotification: n => {
            n.tracked = true;
            // A config reload hands the same notifications over again: keep when they first came
            // (matched by id + app + title, so an id reused after a restart counts as new)
            const key = n.appName + "\u0001" + n.summary;
            const inList = root.items.some(it => it.n.id === n.id);
            const was = root.arrived[n.id];
            const restored = !inList && was !== undefined && was.k === key;
            if (!restored)
                root.arrived[n.id] = { t: Date.now(), k: key };
            root.items = [{ n: n, time: new Date(root.arrived[n.id].t) }].concat(root.items.filter(it => it.n.id !== n.id));
            n.closed.connect(() => {
                root.items = root.items.filter(it => it.n !== n);
                root.hidePopup(n);
            });
            if (restored)
                return; // counted and shown before the reload
            root.saveArrived();
            root.unread += 1;
            // Pop-up unless do-not-disturb or the app is muted (Fuji Settings → Notifications);
            // critical ones always show
            const muted = (Settings.notifications.muted || []).includes(n.appName);
            if (n.urgency === NotificationUrgency.Critical || (!root.dnd && !muted))
                root.popups = [n].concat(root.popups.filter(p => p.id !== n.id)).slice(0, Settings.notifications.maxVisible);
        }
    }

    // When each notification arrived (by id), kept across config reloads
    property var arrived: ({})
    function saveArrived() {
        const keep = {};
        for (const it of items)
            if (arrived[it.n.id] !== undefined)
                keep[it.n.id] = arrived[it.n.id];
        arrived = keep;
        arrivedFile.setText(JSON.stringify(keep));
    }
    FileView {
        id: arrivedFile
        path: Quickshell.env("HOME") + "/.cache/fuji/notification-times.json"
        blockLoading: true
        onLoaded: {
            try {
                root.arrived = JSON.parse(text());
            } catch (e) {}
        }
    }

    FileView {
        id: dndFile
        path: Quickshell.env("HOME") + "/.config/quickshell/dnd"
        onLoaded: root.dnd = text().trim() === "1"
    }

    // Keep the "5 min ago" labels fresh
    property date now: new Date()
    Timer {
        running: root.items.length > 0
        repeat: true
        interval: 30000
        onTriggered: root.now = new Date()
    }

    // `qs ipc call notifications clear` / `hidePopups`
    IpcHandler {
        target: "notifications"
        function clear(): void { root.clearAll(); root.popups = []; }
        function hidePopups(): void { root.popups = []; }
        function clearApp(app: string): void { root.clearApp(app); }
        function clearTitle(title: string): void {
            for (const it of root.items.filter(it => it.n.summary === title))
                root.dismiss(it.n);
        }
    }
}
