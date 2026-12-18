pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Lyrics of what's playing, from LRCLIB (lrclib.net: free, no account). Time-synced when it has
// them ("[01:02.34] line"), so the current line follows the song; plain text otherwise.
// Shown in the media panel, and as a subtitle line on screen when that's on (LyricsOsd.qml).
Singleton {
    id: root

    readonly property var player: Players.current
    readonly property string title: player ? player.trackTitle : ""
    readonly property string artist: player ? player.trackArtist : ""

    property var lines: []          // [{ t: seconds, text }] when synced
    property string plain: ""       // unsynced lyrics
    property string status: ""      // "", "loading", "found", "none"
    property int index: -1          // current line
    property bool onScreen: false   // the subtitle line at the bottom of the screen
    property string key: ""
    property real offset: 0         // timing fix for this song (+ = lyrics later), seconds
    property string manual: ""      // what you searched for yourself (until the song changes)

    readonly property string current: index >= 0 && index < lines.length ? lines[index].text : ""
    readonly property string next: index + 1 < lines.length ? lines[index + 1].text : ""
    readonly property bool synced: lines.length > 0

    // "Michael Jackson - Bad (Official Video) [HD]" → { artist: "Michael Jackson", track: "Bad" }
    function clean(t, a) {
        let track = t.replace(/\s*[\(\[【][^\)\]】]*(official|video|audio|lyric|hd|4k|remaster|visuali[sz]er|live|mv|m\/v)[^\)\]】]*[\)\]】]/gi, "")
            .replace(/\s*[\(\[][^\)\]]*[\)\]]\s*$/g, "")
            .replace(/\s*\|.*$/, "")
            .replace(/\s+(ft\.?|feat\.?)\s.*$/i, "")
            .trim();
        let artistName = (a || "").replace(/\s*-\s*Topic$/i, "").replace(/VEVO$/i, "").trim();
        const dash = track.match(/^(.+?)\s+[-–—]\s+(.+)$/);
        if (dash) {
            artistName = dash[1].trim();
            track = dash[2].trim();
        }
        return { artist: artistName, track: track };
    }

    function parse(lrc) {
        const out = [];
        for (const line of lrc.split("\n")) {
            const text = line.replace(/\[[^\]]*\]/g, "").trim();
            const stamp = /\[(\d+):(\d+(?:\.\d+)?)\]/g; // (no matchAll in QML's JavaScript)
            let m;
            while ((m = stamp.exec(line)) !== null)
                out.push({ t: parseInt(m[1]) * 60 + parseFloat(m[2]), text: text });
        }
        return out.sort((a, b) => a.t - b.t);
    }

    function fetch() {
        const k = title + "|" + artist;
        if (title === "" || (player && player.isLive)) {
            key = k;
            lines = [];
            plain = "";
            status = "";
            return;
        }
        if (k === key)
            return;
        key = k;
        offset = 0;
        manual = "";
        lookUp(clean(title, artist), k);
    }

    // Your own search (when the song wasn't recognised): "artist title"
    function search(q) {
        if (q.trim() === "")
            return;
        manual = q.trim();
        offset = 0;
        lookUp({ artist: "", track: q.trim() }, key, true);
    }

    function lookUp(c, k, loose) {
        lines = [];
        plain = "";
        index = -1;
        status = "loading";
        const length = player && player.length > 0 ? player.length : 0;
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || root.key !== k)
                return;
            let list = [];
            try {
                list = JSON.parse(xhr.responseText);
            } catch (e) {}
            if (!Array.isArray(list) || list.length === 0) {
                root.status = "none";
                return;
            }
            // Only results whose title really is this song (the search also returns loose matches),
            // then: synced first, then the closest length to what's playing
            const words = s => (s || "").toLowerCase().replace(/[^\p{L}\p{N} ]/gu, " ").split(/\s+/).filter(w => w.length > 1);
            const want = words(c.track);
            const fits = r => {
                const got = words(r.trackName);
                if (want.length === 0 || got.length === 0)
                    return false;
                const shared = want.filter(w => got.includes(w)).length;
                return shared / Math.max(want.length, got.length) >= 0.6;
            };
            const score = r => (r.syncedLyrics ? 0 : 10000) + (length > 0 ? Math.abs((r.duration || 0) - length) : 0);
            // (your own search: trust it, take the best of what came back)
            const best = list.filter(r => (r.syncedLyrics || r.plainLyrics) && (root.loose || fits(r))).sort((a, b) => score(a) - score(b))[0];
            if (!best) {
                root.status = best === undefined && list.some(r => r.instrumental) ? "instrumental" : "none";
                return;
            }
            root.lines = best.syncedLyrics ? root.parse(best.syncedLyrics) : [];
            root.plain = best.plainLyrics || "";
            root.status = "found";
            root.tick();
        };
        xhr.open("GET", "https://lrclib.net/api/search?q=" + encodeURIComponent((c.artist + " " + c.track).trim()));
        root.loose = loose === true;
        xhr.send();
    }
    onKeyChanged: { index = -1; lastPos = 0; }
    onOffsetChanged: { lastPos = 0; tick(); }
    Timer { // the title changes a few times while a song loads: wait for it to settle
        id: settle
        interval: 700
        onTriggered: root.fetch()
    }
    onTitleChanged: settle.restart()
    onArtistChanged: settle.restart()

    // The player's position only updates about once a second: count on from the last value
    property bool loose: false
    property real basePos: 0
    property real baseAt: 0
    Connections {
        target: root.player
        ignoreUnknownSignals: true
        function onPositionChanged() {
            root.basePos = root.player.position;
            root.baseAt = Date.now();
        }
    }
    // The position counts on between the player's reports (about one a second). Those reports
    // wobble a little, and some players say 0 for a moment while they catch up: a step back of
    // under 1.5 s, or a sudden 0, is ignored (it made the lyrics jump up); a real seek still counts.
    property real lastPos: 0
    function tick() {
        if (!synced || !player)
            return;
        let pos = basePos + (player.isPlaying ? (Date.now() - baseAt) / 1000 : 0) + 0.25 - offset;
        const back = lastPos - pos;
        if ((back > 0 && back < 1.5) || (basePos === 0 && lastPos > 5 && player.isPlaying))
            pos = lastPos;
        lastPos = pos;
        let i = -1;
        for (let n = 0; n < lines.length && lines[n].t <= pos; n++)
            i = n;
        if (i !== index)
            index = i;
    }
    Timer {
        running: root.synced && root.player !== null && root.player.isPlaying
        interval: 150
        repeat: true
        onTriggered: root.tick()
    }

    onOnScreenChanged: stateFile.setText(JSON.stringify({ onScreen: onScreen }) + "\n")
    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.config/fuji/lyrics.json"
        printErrors: false
        onLoaded: {
            try {
                root.onScreen = JSON.parse(text()).onScreen === true;
            } catch (e) {}
        }
    }

    IpcHandler {
        target: "lyrics"
        function toggleOnScreen(): void { root.onScreen = !root.onScreen; }
        function current(): string { return root.status + ": " + root.current; }
    }
}
