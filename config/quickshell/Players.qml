pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Which media player the bar controls: the one you picked in the media panel, otherwise the one
// playing, otherwise the first. (playerctld only mirrors the others, so it's skipped.)
Singleton {
    id: root

    // The built-in player (MusicPlayer) first while it runs; mpv's own MPRIS entry would duplicate it
    readonly property var list: (MusicPlayer.running ? [MusicPlayer] : []).concat(
        Mpris.players.values.filter(p => !p.dbusName.includes("playerctld") && !(MusicPlayer.running && p.identity.toLowerCase().includes("mpv"))))
    property string pickedName: ""
    readonly property var current: list.find(p => p.dbusName === pickedName) || list.find(p => p.isPlaying) || list[0] || null

    // Media keys (and mouse buttons mapped to them, e.g. the MX Master's gesture button) come here.
    // Play / pause works on everything that makes sound: apps (browser, Spotify…), the built-in
    // player and the nature sounds. Something playing → all of it pauses (and is remembered);
    // nothing playing → what was paused last plays again, or else whatever played most recently.
    property var lastPaused: []    // ids paused by the key: a player's dbusName, or "ambient"
    property string lastActive: "" // what started playing most recently
    property var wasPlaying: []

    function sources() { // ids of what's playing now
        const ids = list.filter(p => p.isPlaying).map(p => p.dbusName);
        if (Ambient.audible)
            ids.push("ambient");
        return ids;
    }
    function playerOf(id) {
        return list.find(p => p.dbusName === id) || null;
    }
    function resume(id) {
        if (id === "ambient") {
            Ambient.resumeAll();
            return;
        }
        const p = playerOf(id);
        if (p)
            p.play();
    }

    function playPause() {
        const now = sources();
        if (now.length > 0) {
            for (const id of now) {
                if (id === "ambient")
                    Ambient.pauseAll();
                else
                    playerOf(id).pause();
            }
            lastPaused = now;
            return;
        }
        const again = lastPaused.filter(id => id === "ambient" ? Ambient.active : playerOf(id) !== null);
        lastPaused = [];
        if (again.length > 0)
            again.forEach(resume);
        else if (lastActive !== "")
            resume(lastActive);
        else if (current)
            current.play();
    }

    // Which source started playing most recently
    Timer {
        running: true
        repeat: true
        interval: 1000
        onTriggered: {
            const now = root.sources();
            const started = now.filter(id => !root.wasPlaying.includes(id));
            if (started.length > 0)
                root.lastActive = started[started.length - 1];
            root.wasPlaying = now;
        }
    }
    function next() {
        if (current && current.canGoNext !== false)
            current.next();
    }
    function previous() {
        if (current)
            current.previous();
    }

    IpcHandler {
        target: "media"
        function playPause(): void { root.playPause(); }
        function next(): void { root.next(); }
        function previous(): void { root.previous(); }
        function current(): string { return root.current ? (root.current === MusicPlayer ? "built-in: " + MusicPlayer.trackTitle : root.current.identity + ": " + root.current.trackTitle) : "none"; }
    }

    // A readable app name: "Mozilla org.mozilla.firefox" → "Firefox", "whatsie" → "Whatsie"
    function name(p) {
        if (!p)
            return "";
        const id = ((p.identity || "") + " " + (p.desktopEntry || "") + " " + (p.dbusName || "")).toLowerCase();
        const known = [["zen", "Zen"], ["firefox", "Firefox"], ["chromium", "Chromium"], ["chrome", "Chrome"], ["brave", "Brave"],
            ["spotify", "Spotify"], ["whatsie", "WhatsApp"], ["telegram", "Telegram"], ["vlc", "VLC"], ["mpv", "mpv"], ["discord", "Discord"]];
        if (p === MusicPlayer)
            return "Fuji player";
        for (const [k, label] of known)
            if (id.includes(k))
                return label;
        const last = (p.identity || "Player").split(/[ .]/).filter(w => w).pop();
        return last.charAt(0).toUpperCase() + last.slice(1);
    }

    function pick(player) {
        pickedName = player ? player.dbusName : "";
    }

    function time(seconds) {
        if (!(seconds >= 0) || !isFinite(seconds))
            return "–:––";
        const s = Math.floor(seconds);
        const h = Math.floor(s / 3600);
        const m = Math.floor((s % 3600) / 60);
        const sec = String(s % 60).padStart(2, "0");
        return h > 0 ? h + ":" + String(m).padStart(2, "0") + ":" + sec : m + ":" + sec;
    }

    // MPRIS doesn't push position updates; ask for them once a second while something plays
    Timer {
        running: root.current !== null && root.current.isPlaying
        repeat: true
        interval: 1000
        onTriggered: root.current.positionChanged()
    }
}
