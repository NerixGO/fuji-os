pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// App store data for the menu: every Flathub app + every Fedora repo package
// (~/.cache/quickshell/store.tsv from scripts/pkg.sh, refreshed once a day). Loaded on first use.
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/quickshell/scripts/pkg.sh"
    property var rows: []   // [{ source, id, name, summary, installed }]
    property var haystack: [] // lowercase "name id summary" per row, for fast search
    property bool loading: false
    property bool loaded: false
    // App icons from the Flathub and Fedora app catalogs: "flatpak:<app id>" / "dnf:<name>" → file
    property var icons: ({})

    function iconFor(row) {
        const hit = icons[row.source + ":" + row.id] || icons[row.source + ":" + row.id.toLowerCase()];
        if (hit)
            return "file://" + hit;
        const themed = Quickshell.iconPath(row.id.toLowerCase(), true); // installed apps / icon theme
        return themed || "";
    }

    function ensureLoaded() {
        if (loaded || loading)
            return;
        loading = true;
        cacheCheck.running = true;
        iconScan.running = true;
    }

    function search(query, limit) {
        const q = query.trim().toLowerCase();
        if (q === "")
            return rows.filter(r => r.source === "flatpak").slice(0, limit); // browse: desktop apps
        const words = q.split(/\s+/);
        const hits = [];
        for (let i = 0; i < haystack.length; i++) {
            if (!words.every(w => haystack[i].includes(w)))
                continue;
            const r = rows[i];
            const name = r.name.toLowerCase();
            // Rank: exact name, name starts with, Flathub apps, then the rest
            const score = (name === q || r.id.toLowerCase() === q ? 0 : name.startsWith(q) ? 1 : 3) + (r.source === "flatpak" ? 0 : 1);
            hits.push({ r, score });
        }
        hits.sort((a, b) => a.score - b.score || a.r.name.localeCompare(b.r.name));
        return hits.slice(0, limit).map(h => h.r);
    }

    function install(row) {
        Quickshell.execDetached(["bash", script, "install", row.source, row.id]);
    }

    function remove(kind, name) {
        Quickshell.execDetached(["bash", script, "remove", kind, name]);
    }

    // Rebuild the cache if it's missing or older than a day, then read it
    Process {
        id: cacheCheck
        command: ["sh", "-c", `f="$HOME/.cache/quickshell/store.tsv"; [ -s "$f" ] && [ -n "$(find "$f" -mmin -1440)" ] || bash "$1" refresh >/dev/null; cat "$f"`, "sh", root.script]
        stdout: StdioCollector {
            onStreamFinished: {
                const rows = [];
                const hay = [];
                for (const line of this.text.split("\n")) {
                    const f = line.split("\t");
                    if (f.length < 5)
                        continue;
                    rows.push({ source: f[0], id: f[1], name: f[2], summary: f[3], installed: f[4] === "1" });
                    hay.push((f[2] + " " + f[1] + " " + f[3]).toLowerCase());
                }
                root.rows = rows;
                root.haystack = hay;
                root.loading = false;
                root.loaded = true;
            }
        }
    }

    Process {
        id: iconScan
        command: ["sh", "-c", `
            for f in /var/lib/flatpak/appstream/flathub/x86_64/active/icons/64x64/*.png; do echo "flatpak	$f"; done
            for f in /usr/share/swcatalog/icons/*/64x64/*.png; do echo "dnf	$f"; done`]
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                for (const line of this.text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab < 0)
                        continue;
                    const src = line.slice(0, tab), path = line.slice(tab + 1);
                    const name = path.slice(path.lastIndexOf("/") + 1, -4);
                    map[src + ":" + name] = path;
                    map[src + ":" + name.toLowerCase()] = path;
                }
                root.icons = map;
            }
        }
    }
}
