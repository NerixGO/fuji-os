pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Installed apps: categories (KDE menu style), favorites, search, launching, desktop shortcuts
Singleton {
    id: root

    readonly property var all: {
        const seen = {};
        return DesktopEntries.applications.values
            .filter(e => !e.noDisplay && !seen[e.id] && (seen[e.id] = true))
            .sort((a, b) => a.name.localeCompare(b.name));
    }

    // Menu categories, in order; an app goes in the first one its desktop-file categories match
    readonly property var categories: [
        { id: "Game", label: "Games", icon: "sports_esports", match: ["Game"] },
        { id: "Internet", label: "Internet", icon: "language", match: ["Network", "WebBrowser", "Email", "Chat"] },
        { id: "Multimedia", label: "Multimedia", icon: "music_video", match: ["AudioVideo", "Audio", "Video"] },
        { id: "Graphics", label: "Graphics", icon: "palette", match: ["Graphics"] },
        { id: "Development", label: "Development", icon: "code", match: ["Development"] },
        { id: "Office", label: "Office", icon: "description", match: ["Office"] },
        { id: "Education", label: "Education", icon: "school", match: ["Education", "Science"] },
        { id: "Settings", label: "Settings", icon: "tune", match: ["Settings"] },
        { id: "System", label: "System", icon: "memory", match: ["System"] },
        { id: "Utility", label: "Utilities", icon: "handyman", match: ["Utility"] },
        { id: "Other", label: "Other", icon: "apps", match: [] }
    ]

    function categoryOf(entry) {
        for (const c of categories)
            if (c.match.some(m => entry.categories.includes(m)))
                return c.id;
        return "Other";
    }

    // Apps per category, computed once whenever the app list changes (keeps the menu snappy)
    readonly property var byCategory: {
        const map = {};
        for (const c of categories)
            map[c.id] = [];
        for (const e of all)
            map[categoryOf(e)].push(e);
        return map;
    }

    function inCategory(id) {
        if (id === "Favorites")
            return favorites.map(fid => all.find(e => e.id === fid)).filter(e => e !== undefined);
        if (id === "All")
            return all;
        return byCategory[id] || [];
    }

    // How an app was installed and whether it can be uninstalled (scripts/pkg.sh which)
    function packageInfo(entry, callback) {
        const proc = pkgQuery.createObject(root, { appId: entry.id, callback: callback });
        proc.running = true;
    }

    Component {
        id: pkgQuery
        Process {
            id: q
            property string appId
            property var callback
            command: ["bash", Quickshell.env("HOME") + "/.config/quickshell/scripts/pkg.sh", "which", appId]
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        q.callback(JSON.parse(this.text));
                    } catch (e) {}
                    q.destroy();
                }
            }
        }
    }

    function search(query, limit) {
        const q = query.trim().toLowerCase();
        if (q === "")
            return [];
        const score = e => {
            const name = e.name.toLowerCase();
            if (name.startsWith(q))
                return 0;
            if (name.split(/[\s\-_.]/).some(w => w.startsWith(q)))
                return 1;
            if (name.includes(q))
                return 2;
            const extra = [e.genericName, e.comment, e.execString].concat(e.keywords).join(" ").toLowerCase();
            return extra.includes(q) ? 3 : 9;
        };
        const hits = all.map(e => ({ e, s: score(e) })).filter(x => x.s < 9).sort((a, b) => a.s - b.s).map(x => x.e);
        return limit ? hits.slice(0, limit) : hits;
    }

    // iconPath(name, true) returns "" when the icon doesn't exist; then use a generic app icon.
    // (The iconPath(name, "fallback") form produced unloadable "name?fallback=..." paths here.)
    function icon(name) {
        return Quickshell.iconPath(name, true) || Quickshell.iconPath("application-x-executable");
    }

    function iconOf(entry) {
        return icon(entry.icon);
    }

    function launch(entry) {
        if (!entry)
            return;
        entry.execute();
        // Most recently used first (~/.config/fuji/recent-apps.json), for the menu and Spotlight
        recent = [entry.id].concat(recent.filter(id => id !== entry.id)).slice(0, 12);
        recentFile.setText(JSON.stringify(recent) + "\n");
    }

    property var recent: []
    readonly property var recentEntries: recent.map(id => all.find(e => e.id === id)).filter(e => e)
    FileView {
        id: recentFile
        path: Quickshell.env("HOME") + "/.config/fuji/recent-apps.json"
        printErrors: false // optional file
        onLoaded: {
            try {
                root.recent = JSON.parse(text());
            } catch (e) {}
        }
    }

    // ---- Favorites (~/.config/quickshell/favorites.json) ----
    property var favorites: []

    function isFavorite(entry) {
        return favorites.includes(entry.id);
    }

    function toggleFavorite(entry) {
        favorites = isFavorite(entry) ? favorites.filter(id => id !== entry.id) : favorites.concat([entry.id]);
        favoritesFile.setText(JSON.stringify(favorites, null, 2) + "\n");
    }

    FileView {
        id: favoritesFile
        path: Quickshell.env("HOME") + "/.config/quickshell/favorites.json"
        onLoaded: {
            try {
                root.favorites = JSON.parse(text());
            } catch (e) {}
        }
    }

    // ---- Editing the menu (scripts/appedit.py writes personal copies to ~/.local/share/applications) ----
    readonly property string editor: Quickshell.env("HOME") + "/.config/quickshell/scripts/appedit.py"

    // What goes in a desktop file's Categories= to land in one of our categories
    function categoryValue(id) {
        const c = categories.find(c => c.id === id);
        return c && c.match.length > 0 ? c.match[0] + ";" : "";
    }

    function edit(args) {
        Quickshell.execDetached(["python3", editor].concat(args));
    }

    function moveTo(entry, categoryId) {
        edit(["move", entry.id, categoryValue(categoryId)]);
    }

    function hide(entry) {
        edit(["hide", entry.id]);
        if (isFavorite(entry))
            toggleFavorite(entry);
    }

    function restore(entry) {
        edit(["restore", entry.id]);
    }

    // entry = null creates a new app
    function save(entry, fields) {
        const f = { name: fields.name, exec: fields.exec, icon: fields.icon, categories: categoryValue(fields.category) };
        edit(entry ? ["edit", entry.id, JSON.stringify(f)] : ["new", JSON.stringify(f)]);
    }

    function openLocation(entry) {
        Quickshell.execDetached(["sh", "-c", `
            for d in "$HOME/.local/share/applications" /usr/local/share/applications /usr/share/applications \\
                     "$HOME/.local/share/flatpak/exports/share/applications" /var/lib/flatpak/exports/share/applications; do
                [ -f "$d/$1.desktop" ] && exec dolphin --select "$d/$1.desktop"
            done`, "sh", entry.id]);
    }
}
