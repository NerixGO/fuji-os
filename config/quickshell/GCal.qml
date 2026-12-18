pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Calendar for the bar and the calendar panel (scripts/fuji_calendar.py): a local calendar that
// always works, any online calendars added by their iCal / ICS link (Google, Outlook, iCloud,
// Proton, Nextcloud, holidays…), and optionally a Google sign-in for editing Google events.
// Calendars synced by vdirsyncer (Google, iCloud, Nextcloud… as folders of .ics files) are
// editable and work offline; "Set up sync" runs ~/.config/fuji/system/fuji-calsync-setup.
// Event colors: local / Google by importance (green = normal, yellow = important, red = urgent),
// subscriptions in their own color.
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/quickshell/scripts/fuji_calendar.py"

    property string status: "loading" // loading / ready / error
    property string message: ""       // last error (shown in the panel)
    property var warnings: []         // per-calendar problems, e.g. "Outlook: offline, showing the last copy"
    property var sources: ({ local: { enabled: true, count: 0 }, google: { enabled: true, connected: false, client: false }, subscriptions: [] })
    property var upcoming: []         // today .. +30 days
    property var monthEvents: []      // the month shown in the panel (± a week)
    property string monthFrom: ""
    property string monthTo: ""
    property bool busy: false
    property bool connecting: false   // Google sign-in running in the browser
    property bool syncing: false      // "Sync now" running

    // Synced folders: { installed, configured, lastSync, calendars: [{ id, name, color, count, enabled }] }
    readonly property var synced: sources.vdir || ({ installed: false, configured: false, lastSync: 0, calendars: [] })
    readonly property bool syncReady: synced.configured === true && synced.calendars.length > 0
    // Calendars new events can be saved to (Google's holidays / birthdays / week numbers are read-only)
    readonly property var writableSynced: synced.calendars.filter(c => c.enabled && !/holiday|birthday|week numbers|#contacts|#weeknum/i.test(c.name + " " + c.id))

    readonly property bool googleConnected: sources.google && sources.google.connected === true
    readonly property bool googleFeed: sources.googleFeed === true // a Google calendar added by its secret link

    // Closest event that hasn't ended yet
    readonly property var next: {
        const now = new Date();
        return upcoming.find(e => endOf(e) > now) || null;
    }

    function colorOf(event) {
        if (event.importance === "urgent")
            return Theme.red;
        if (event.importance === "important")
            return Theme.yellow;
        if (event.color)
            return event.color;
        return event.importance === "urgent" ? Theme.red : event.importance === "important" ? Theme.yellow : Theme.accent2;
    }

    function canEdit(e) {
        return e.source === "local" || e.source === "vdir" || (e.source === "google" && e.editable === true);
    }

    // ---- Tags ----
    // [{ name, count }] from every event Fuji knows (search index + the next 30 days), most used first
    readonly property var allTags: {
        const seen = {};
        for (const e of searchLoaded ? searchIndex : upcoming) // one row per event
            for (const t of e.tags || []) {
                const k = t.toLowerCase();
                if (!seen[k])
                    seen[k] = { name: t, count: 0 };
                seen[k].count++;
            }
        return Object.values(seen).sort((a, b) => b.count - a.count || a.name.localeCompare(b.name));
    }
    function tagColor(tag) {
        let h = 0;
        for (let i = 0; i < tag.length; i++)
            h = (h * 31 + tag.toLowerCase().charCodeAt(i)) % 360;
        return Qt.hsla(h / 360, 0.6, 0.68, 1);
    }

    // ---- Reminders (minutes before the start; negative = after, for all-day events: -540 = 9:00 that day) ----
    readonly property var reminderChoices: [
        { m: 0, label: "At start" }, { m: 5, label: "5 min" }, { m: 10, label: "10 min" }, { m: 15, label: "15 min" },
        { m: 30, label: "30 min" }, { m: 60, label: "1 h" }, { m: 120, label: "2 h" }, { m: 1440, label: "1 day" },
        { m: 2880, label: "2 days" }, { m: 10080, label: "1 week" }
    ]
    readonly property var allDayReminderChoices: [
        { m: -540, label: "That day, 9:00" }, { m: 900, label: "Day before, 9:00" }, { m: 2340, label: "2 days before" }, { m: 9540, label: "1 week before" }
    ]
    function reminderText(m, allDay) {
        const pick = (allDay ? allDayReminderChoices : reminderChoices).find(c => c.m === m);
        if (pick)
            return allDay || m === 0 ? pick.label : pick.label + " before";
        if (m < 0)
            return "At " + Qt.formatTime(new Date(2000, 0, 1, 0, -m), "HH:mm") + " that day";
        if (m % 1440 === 0)
            return m / 1440 + (m === 1440 ? " day" : " days") + " before";
        if (m % 60 === 0)
            return m / 60 + " h before";
        return m + " min before";
    }
    function remindersText(list, allDay) {
        return (list || []).slice().sort((a, b) => a - b).map(m => reminderText(m, allDay)).join(", ");
    }

    // A notification when a reminder is due (checked every 30 s; each one fires once)
    property var fired: ({})
    function checkReminders() {
        const now = Date.now();
        let changed = false;
        for (const e of upcoming) {
            for (const m of e.reminders || []) {
                const at = startOf(e).getTime() - m * 60000;
                if (at > now || now - at > 15 * 60000) // not yet, or missed long ago (PC was off)
                    continue;
                const key = (e.uid || e.id) + "|" + e.start + "|" + m;
                if (fired[key])
                    continue;
                fired[key] = now;
                changed = true;
                notifyEvent(e);
            }
        }
        if (changed) {
            for (const k of Object.keys(fired))
                if (now - fired[k] > 3 * 86400000)
                    delete fired[k];
            firedFile.setText(JSON.stringify(fired));
        }
    }
    function notifyEvent(e) {
        const mins = Math.round((startOf(e).getTime() - Date.now()) / 60000);
        const when = e.allDay ? whenText(e) + " · all day"
            : (mins <= 0 ? "Now" : mins < 60 ? "In " + mins + " min" : mins < 24 * 60 ? "In " + Math.round(mins / 60) + " h" : whenText(e)) + " · " + timeRange(e);
        const body = when + (e.location ? "\n" + e.location : "");
        Quickshell.execDetached(["sh", "-c", 'a=$(notify-send -a Calendar -i x-office-calendar -A open=Open -- "$1" "$2"); [ "$a" = open ] && qs ipc call panel toggle calendar', "sh", e.title, body]);
    }
    FileView {
        id: firedFile
        path: Quickshell.env("HOME") + "/.cache/fuji/calendar-reminders.json"
        onLoaded: {
            try {
                root.fired = JSON.parse(text());
            } catch (e) {}
        }
    }
    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.checkReminders()
    }

    // ---- Search: every event from a year ago to two years ahead (one row per event) ----
    property var searchIndex: []
    property bool searchLoaded: false
    function loadSearch() {
        run(["search"], r => {
            if (r && r.events) {
                for (const e of r.events) { // what a query is matched against
                    const d = startOf(e);
                    e._hay = [e.title, e.location, e.description, e.calendar, (e.tags || []).map(t => "#" + t).join(" "),
                        Qt.formatDate(d, "dddd d MMMM yyyy"), Qt.formatDate(d, "ddd d MMM yyyy-MM-dd")].join(" ").toLowerCase();
                }
                searchIndex = r.events;
                searchLoaded = true;
            }
        });
    }
    // Words must all match (name, place, notes, calendar, date); "#word" matches tags
    function search(query) {
        const words = query.toLowerCase().split(/\s+/).filter(w => w !== "");
        if (words.length === 0)
            return [];
        return searchIndex.filter(e => words.every(w => w[0] === "#" && w.length > 1
            ? (e.tags || []).some(t => t.toLowerCase().startsWith(w.slice(1)))
            : e._hay.indexOf(w) >= 0)).sort((a, b) => startOf(a) - startOf(b));
    }

    // ---- Repeat rules (iCal RRULE, e.g. "FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;UNTIL=20261220") ----
    readonly property var dayCodes: ["SU", "MO", "TU", "WE", "TH", "FR", "SA"] // Date.getDay() order
    readonly property var weekOrder: ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]
    readonly property var dayNames: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    function dayName(code) {
        return dayNames[dayCodes.indexOf(code)];
    }
    function sortDays(days) {
        return weekOrder.filter(d => days.indexOf(d) >= 0);
    }
    function nthName(n) {
        return n === -1 ? "last" : ["", "first", "second", "third", "fourth", "fifth"][n];
    }

    // RRULE → { freq: none / daily / weekly / monthly / yearly / custom, interval, days, nth, monthDay, until, count }
    // "custom": something the editor can't show (it's then kept exactly as it is)
    function parseRule(rule) {
        const r = { freq: "none", interval: 1, days: [], nth: 0, monthDay: 0, until: null, count: 0 };
        if (!rule)
            return r;
        const parts = {};
        for (const p of String(rule).replace(/^RRULE:/i, "").split(";")) {
            const i = p.indexOf("=");
            if (i > 0)
                parts[p.slice(0, i).toUpperCase()] = p.slice(i + 1).toUpperCase();
        }
        const freq = (parts.FREQ || "").toLowerCase();
        if (["daily", "weekly", "monthly", "yearly"].indexOf(freq) < 0 || Object.keys(parts).some(k => ["FREQ", "INTERVAL", "COUNT", "UNTIL", "BYDAY", "WKST", "BYMONTHDAY"].indexOf(k) < 0)) {
            r.freq = "custom";
            return r;
        }
        r.freq = freq;
        r.interval = Math.max(1, parseInt(parts.INTERVAL || "1") || 1);
        r.count = parseInt(parts.COUNT || "0") || 0;
        const u = parts.UNTIL;
        if (u && u.length >= 8) {
            const d = u.length === 8 ? new Date(+u.slice(0, 4), +u.slice(4, 6) - 1, +u.slice(6, 8))
                : new Date(Date.UTC(+u.slice(0, 4), +u.slice(4, 6) - 1, +u.slice(6, 8), +u.slice(9, 11), +u.slice(11, 13), +u.slice(13, 15)));
            r.until = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        }
        if (parts.BYMONTHDAY) {
            if (freq !== "monthly" || parts.BYDAY || !/^\d{1,2}$/.test(parts.BYMONTHDAY))
                r.freq = "custom";
            else
                r.monthDay = parseInt(parts.BYMONTHDAY);
        }
        if (parts.BYDAY) {
            const items = parts.BYDAY.split(",");
            if (freq === "weekly" && items.every(d => weekOrder.indexOf(d) >= 0)) {
                r.days = items;
            } else if (freq === "monthly" && items.length === 1 && /^([+]?[1-5]|-1)(MO|TU|WE|TH|FR|SA|SU)$/.test(items[0])) {
                r.nth = parseInt(items[0]);
                r.days = [items[0].slice(-2)];
            } else {
                r.freq = "custom";
            }
        }
        return r;
    }

    function buildRule(r, allDay) {
        if (r.freq === "none" || r.freq === "custom")
            return "";
        let s = "FREQ=" + r.freq.toUpperCase();
        if (r.interval > 1)
            s += ";INTERVAL=" + r.interval;
        if (r.freq === "weekly" && r.days.length)
            s += ";BYDAY=" + sortDays(r.days).join(",");
        if (r.freq === "monthly" && r.nth !== 0 && r.days.length)
            s += ";BYDAY=" + r.nth + r.days[0];
        else if (r.freq === "monthly" && r.monthDay)
            s += ";BYMONTHDAY=" + r.monthDay;
        if (r.until) {
            if (allDay)
                s += ";UNTIL=" + Qt.formatDate(r.until, "yyyyMMdd");
            else // end of that day, in UTC
                s += ";UNTIL=" + new Date(r.until.getFullYear(), r.until.getMonth(), r.until.getDate(), 23, 59, 59).toISOString().replace(/[-:]/g, "").slice(0, 15) + "Z";
        } else if (r.count > 0) {
            s += ";COUNT=" + r.count;
        }
        return s;
    }

    // "Every 2 weeks on Mon, Wed · until 20 Dec 2026"
    function describeRule(rule, start) {
        const r = typeof rule === "string" ? parseRule(rule) : rule;
        if (r.freq === "none")
            return "Doesn't repeat";
        if (r.freq === "custom")
            return "Custom repeat";
        const unit = { daily: "day", weekly: "week", monthly: "month", yearly: "year" }[r.freq];
        let s = r.interval === 1 ? "Every " + unit : "Every " + r.interval + " " + unit + "s";
        if (r.freq === "weekly") {
            const days = sortDays(r.days.length ? r.days : [dayCodes[start.getDay()]]);
            s += days.join() === "MO,TU,WE,TH,FR" ? " on weekdays" : days.join() === "SA,SU" ? " on weekends"
                : days.length === 7 ? " on every day" : days.length === 1 ? " on " + dayName(days[0])
                : " on " + days.map(d => dayName(d).slice(0, 3)).join(", ");
        } else if (r.freq === "monthly") {
            s += r.nth !== 0 ? " on the " + nthName(r.nth) + " " + dayName(r.days[0]) : " on day " + (r.monthDay || start.getDate());
        } else if (r.freq === "yearly") {
            s += " on " + Qt.formatDate(start, "d MMMM");
        }
        if (r.until)
            s += "  ·  until " + Qt.formatDate(r.until, "d MMM yyyy");
        else if (r.count > 0)
            s += "  ·  " + r.count + " times";
        return s;
    }

    function nthWeekday(y, m, wd, n) {
        if (n > 0) {
            const first = new Date(y, m, 1);
            return new Date(y, m, 1 + (wd - first.getDay() + 7) % 7 + (n - 1) * 7);
        }
        const last = new Date(y, m + 1, 0);
        return new Date(y, m + 1, -((last.getDay() - wd + 7) % 7));
    }

    // Days the rule falls on between from and to: { "2026-10-05": true, … } (for the month preview)
    function occurrences(r, start, from, to) {
        const out = {};
        if (r.freq === "none" || r.freq === "custom")
            return out;
        const s0 = new Date(start.getFullYear(), start.getMonth(), start.getDate());
        const end = r.until && r.until < to ? r.until : to;
        let n = 0;
        for (let k = 0; k < 3000; k++) {
            let batch = [], marker;
            if (r.freq === "daily") {
                marker = new Date(s0.getFullYear(), s0.getMonth(), s0.getDate() + k * r.interval);
                batch = [marker];
            } else if (r.freq === "weekly") {
                marker = new Date(s0.getFullYear(), s0.getMonth(), s0.getDate() - (s0.getDay() + 6) % 7 + k * 7 * r.interval);
                const days = r.days.length ? r.days : [dayCodes[s0.getDay()]];
                for (let i = 0; i < 7; i++)
                    if (days.indexOf(weekOrder[i]) >= 0)
                        batch.push(new Date(marker.getFullYear(), marker.getMonth(), marker.getDate() + i));
            } else if (r.freq === "monthly") {
                marker = new Date(s0.getFullYear(), s0.getMonth() + k * r.interval, 1);
                if (r.nth !== 0) {
                    const d = nthWeekday(marker.getFullYear(), marker.getMonth(), dayCodes.indexOf(r.days[0]), r.nth);
                    if (d.getMonth() === marker.getMonth())
                        batch = [d];
                } else {
                    const day = r.monthDay || s0.getDate();
                    const d = new Date(marker.getFullYear(), marker.getMonth(), day);
                    if (d.getDate() === day)
                        batch = [d];
                }
            } else {
                marker = new Date(s0.getFullYear() + k * r.interval, s0.getMonth(), 1);
                const d = new Date(marker.getFullYear(), s0.getMonth(), s0.getDate());
                if (d.getDate() === s0.getDate())
                    batch = [d];
            }
            if (marker > end)
                break;
            for (const d of batch) {
                if (d < s0 || d > end)
                    continue;
                if (r.count && ++n > r.count)
                    return out;
                if (d >= from)
                    out[isoDate(d)] = true;
            }
        }
        return out;
    }

    // A repeating event's first day (editing changes the whole series)
    function seriesStartOf(e) {
        if (!e.seriesStart)
            return startOf(e);
        return e.seriesStart.length === 10 ? new Date(e.seriesStart + "T00:00:00") : new Date(e.seriesStart);
    }

    function startOf(e) {
        return e.allDay ? new Date(e.start + "T00:00:00") : new Date(e.start);
    }

    function endOf(e) {
        return e.allDay ? new Date(e.end + "T00:00:00") : new Date(e.end);
    }

    function isoDate(d) {
        return Qt.formatDate(d, "yyyy-MM-dd");
    }

    function onDay(list, day) {
        const from = new Date(day.getFullYear(), day.getMonth(), day.getDate());
        const to = new Date(day.getFullYear(), day.getMonth(), day.getDate() + 1);
        return list.filter(e => startOf(e) < to && endOf(e) > from);
    }

    // "Today 18:00", "Tomorrow · all day", "Mon 29 Sep 09:30"
    function whenText(e) {
        const start = startOf(e);
        const today = new Date();
        const days = Math.round((new Date(start.getFullYear(), start.getMonth(), start.getDate()) - new Date(today.getFullYear(), today.getMonth(), today.getDate())) / 86400000);
        const day = days <= 0 ? "Today" : days === 1 ? "Tomorrow" : Qt.formatDate(start, "ddd d MMM");
        return e.allDay ? day : day + " " + Qt.formatTime(start, "HH:mm");
    }

    function timeRange(e) {
        return e.allDay ? "All day" : Qt.formatTime(startOf(e), "HH:mm") + "–" + Qt.formatTime(endOf(e), "HH:mm");
    }

    // ---- Commands ----
    function run(args, onResult) {
        const proc = runner.createObject(root, { args: args, callback: onResult });
        proc.running = true;
    }

    function ok(r) {
        if (r && r.error) {
            message = r.message || "Calendar error";
            return false;
        }
        message = "";
        return true;
    }

    function refresh() {
        run(["sources"], r => {
            if (r && !r.error)
                sources = r;
        });
        const today = new Date();
        run(["events", isoDate(today), isoDate(new Date(today.getTime() + 30 * 86400000))], r => {
            if (r && r.events) {
                upcoming = r.events;
                warnings = r.warnings || [];
                status = "ready";
            } else {
                status = "error";
                ok(r);
            }
        });
        if (monthFrom !== "")
            loadMonth(monthFrom, monthTo);
    }

    function loadMonth(from, to) {
        monthFrom = from;
        monthTo = to;
        run(["events", from, to], r => {
            if (r && r.events && from === monthFrom)
                monthEvents = r.events;
        });
    }

    function afterChange(r) {
        busy = false;
        if (ok(r)) {
            refresh();
            if (searchLoaded)
                loadSearch();
        }
    }

    // fields: { title, date, allDay, start, end, importance, repeat, target: "local" | "google" }
    function add(fields) {
        busy = true;
        run(["add", JSON.stringify(fields)], r => {
            if (r && r.url) // "Save to Google" without a sign-in: Google's pre-filled page
                Qt.openUrlExternally(r.url);
            afterChange(r);
        });
    }

    function update(event, fields) {
        if (!canEdit(event)) {
            if (event.webLink)
                Qt.openUrlExternally(event.webLink);
            return;
        }
        busy = true;
        run(["update", event.source, event.calendarId, event.id, JSON.stringify(fields)], afterChange);
    }

    function remove(event) {
        if (!canEdit(event)) {
            if (event.webLink)
                Qt.openUrlExternally(event.webLink);
            return;
        }
        busy = true;
        run(["delete", event.source, event.calendarId, event.id], afterChange);
    }

    // Online calendar by its iCal / ICS link
    function subscribe(url, onDone) {
        busy = true;
        run(["subscribe", url], r => {
            busy = false;
            const good = ok(r);
            if (good)
                refresh();
            onDone(good);
        });
    }

    function unsubscribe(id) {
        run(["unsubscribe", id], afterChange);
    }

    function setEnabled(id, on) {
        run(["toggle", id, on ? "on" : "off"], afterChange);
    }

    function importFile(path) {
        busy = true;
        run(["import", path], afterChange);
    }

    function connectGoogle() {
        connecting = true;
        run(["auth"], r => {
            connecting = false;
            afterChange(r);
        });
    }

    // Synced calendars: download / upload now
    function syncNow() {
        if (syncing)
            return;
        syncing = true;
        run(["sync"], r => {
            syncing = false;
            afterChange(r);
        });
    }

    // One-time setup in a small terminal: install, sign in to Google in the browser, first sync
    // relogin: sign in to Google again (test-mode Google apps sign you out every 7 days)
    function setupSync(relogin) {
        Settings.openInTerminal(Quickshell.env("HOME") + "/.config/fuji/system/fuji-calsync-setup" + (relogin ? " --relogin" : ""), "760x520");
    }
    readonly property bool signInExpired: (message + " " + (synced.lastError || "")).indexOf("sign-in expired") >= 0

    function lastSyncText() {
        if (!synced.lastSync)
            return "Never synced";
        const min = Math.round((Date.now() - synced.lastSync) / 60000);
        return min < 1 ? "Synced just now" : min < 60 ? "Synced " + min + " min ago" : "Synced " + Math.round(min / 60) + " h ago";
    }

    IpcHandler {
        target: "calendar"
        function refresh(): void {
            root.refresh();
        }
    }

    function signOutGoogle() {
        run(["signout"], afterChange);
    }

    Component {
        id: runner

        Process {
            id: proc
            property var args: []
            property var callback: null
            command: ["python3", root.script].concat(args)
            stdout: StdioCollector {
                onStreamFinished: {
                    let result;
                    try {
                        result = JSON.parse(this.text);
                    } catch (e) {
                        result = { error: "error", message: "Calendar helper failed" };
                    }
                    if (proc.callback)
                        proc.callback(result);
                    proc.destroy();
                }
            }
        }
    }

    Timer {
        running: true
        repeat: true
        triggeredOnStart: true
        interval: 5 * 60 * 1000
        onTriggered: root.refresh()
    }
}
