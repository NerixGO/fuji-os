pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Built-in background player: mpv (audio only) playing a YouTube search, a radio station, a search
// result or your ~/Music library. mpv runs as its own process (bar reloads don't stop the music) and
// is controlled only through its IPC socket, so "playing" means "mpv answers", never a guess.
// --vo=null --hwdec=no: audio only never opens a GPU (a leftover mpv once kept the NVIDIA card busy for the Windows VM).
// It looks like an MPRIS player to the bar and media panel (Players.qml lists it first).
Singleton {
    id: root

    // Stations are YouTube live streams, found by a search (so a station doesn't break when one
    // stream ends). The stream found is remembered (~/.cache/fuji/stations.json), with its direct
    // address (good for a few hours): the next time it starts in ~3 s instead of ~7, and a fresh
    // search in the background keeps it current.
    readonly property var stations: [
        { label: "Lofi", icon: "headphones", colors: ["#7f6bff", "#ff8fb1"], query: "lofi hip hop radio live" },
        { label: "Synthwave", icon: "nightlife", colors: ["#ff3ea5", "#5b2cff"], query: "synthwave radio live retrowave" },
        { label: "Jazz", icon: "piano", colors: ["#d4a052", "#6b3f1d"], query: "jazz radio live" },
        { label: "Classical", icon: "music_note", colors: ["#c9b98a", "#3c4a6b"], query: "classical music radio live" },
        { label: "Rock", icon: "electric_bolt", colors: ["#ff4d3d", "#2b1a1a"], query: "classic rock radio live 24/7 greatest hits" },
        { label: "Phonk", icon: "speed", colors: ["#9b2cff", "#111122"], query: "drift phonk radio live 24/7" },
        { label: "Deep house", icon: "equalizer", colors: ["#16c7c7", "#173a6b"], query: "deep house radio live" },
        { label: "City pop", icon: "location_city", colors: ["#ffb347", "#ff5f9e"], query: "japanese city pop radio live" }
    ]

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    // ---- Connection state ----
    property string socketPath: ""   // current mpv's socket (a new one per playback)
    property bool connected: false   // mpv has answered on it
    property bool launching: false   // started, waiting for mpv to answer
    property bool probing: true      // right after (re)load: re-attach to a player still running
    readonly property bool running: connected || launching

    // ---- What's playing (filled from mpv) ----
    property string source: ""       // "Classical radio", "Fnaf · shuffle", "Daft Punk"
    property string mediaTitle: ""
    property string thumb: ""
    property bool paused: false
    property real timePos: 0
    property real duration: 0
    property real mpvVolume: 80
    property int playlistPos: 0
    property int playlistCount: 1
    property string currentPath: ""  // file mpv is playing (to highlight it in My Music)
    property string nowLoading: ""
    property var queue: []           // mpv's playlist: [{ title, file, current }] (the Queue tab)

    // Titles worth showing: not link leftovers ("watch?v=…", URLs, ytsearch), without the date and
    // time YouTube appends to live streams ("… 2026-10-01 15:40")
    function cleanTitle(t) {
        t = String(t || "").trim();
        if (t === "" || t.startsWith("ytsearch") || t.includes("://") || /^watch\?v=/.test(t) || /^[\w-]{11}$/.test(t))
            return "";
        return t.replace(/\s+\d{4}-\d{2}-\d{2}(\s+\d{1,2}:\d{2})?\s*$/, "").trim();
    }

    // ---- Same shape as an MPRIS player, so the bar / media panel can use it directly ----
    readonly property string dbusName: "quickshell.builtin"
    readonly property string identity: "Built-in player"
    // a radio's remembered stream (title, cover) when nothing better is known
    readonly property var stationNow: source.endsWith(" radio") ? stationCache[source.slice(0, -6)] || null : null
    // the station playing (its icon and colours are the cover: streams' own thumbnails are hit and miss)
    readonly property var stationInfo: source.endsWith(" radio") ? stations.find(st => st.label === source.slice(0, -6)) || null : null
    readonly property var stationOptions: stationNow && stationNow.options ? stationNow.options : []
    readonly property string trackTitle: mediaTitle !== "" ? mediaTitle : nowLoading !== "" ? nowLoading : stationNow ? cleanTitle(stationNow.title) : ""
    readonly property string trackArtist: source === "Queue" ? "" : source // (not a name: the list you queued)
    readonly property string trackAlbum: ""
    // The cover of the song playing now: what we know about it, else YouTube's picture for the
    // link, else the cover inside the file (or cover.jpg next to it), else the playback's picture
    readonly property string trackArtUrl: {
        if (stationInfo !== null)
            return ""; // drawn from the station's icon and colours instead
        const k = known[currentPath];
        if (k && k.thumb)
            return k.thumb;
        const yt = /(?:[?&]v=|youtu\.be\/)([\w-]{11})/.exec(currentPath);
        if (yt)
            return "https://i.ytimg.com/vi/" + yt[1] + "/hqdefault.jpg";
        if (localCover !== "" && coverOf === currentPath)
            return "file://" + localCover;
        return thumb !== "" ? thumb : stationNow ? stationNow.thumb || "" : "";
    }

    // Cover art of a local file: pulled out once per song into the runtime folder
    property string localCover: ""
    property string coverOf: ""
    onCurrentPathChanged: {
        identifyStation();
        if (!currentPath.startsWith("/"))
            return;
        coverProc.path = currentPath;
        coverProc.running = false;
        coverProc.running = true;
    }
    Process {
        id: coverProc
        property string path
        command: ["sh", "-c", `out="$XDG_RUNTIME_DIR/fuji-cover-$(printf '%s' "$1" | md5sum | cut -c1-12).jpg"
            if [ ! -s "$out" ]; then
                ffmpeg -loglevel error -y -i "$1" -an -frames:v 1 -vf "scale=300:-2" "$out" 2>/dev/null ||
                for c in cover folder front album Cover Folder Front; do
                    for e in jpg jpeg png; do
                        [ -f "$(dirname "$1")/$c.$e" ] && { ffmpeg -loglevel error -y -i "$(dirname "$1")/$c.$e" -vf "scale=300:-2" "$out"; break 2; }
                    done
                done
            fi
            [ -s "$out" ] && echo "$out"`, "sh", path]
        stdout: StdioCollector {
            onStreamFinished: {
                root.localCover = this.text.trim();
                root.coverOf = coverProc.path;
                // and the next song's, so ⏭ shows it at once
                const n = root.queue[root.playlistPos + 1];
                if (n && n.file.startsWith("/")) {
                    nextCover.command = coverProc.command.slice(0, -1).concat([n.file]);
                    nextCover.running = true;
                }
            }
        }
    }
    Process { id: nextCover } // (just fills the cover cache)
    readonly property bool isPlaying: running && !paused
    readonly property bool canPlay: connected
    readonly property bool canPause: connected
    // Live streams report their replay window as "duration" and play at its end
    // Live: radio stations are live from the start; anything else becomes live (and stays live
    // until the next thing plays) once its "duration" keeps pace with the position, like streams do
    property bool liveStation: false
    property bool liveDetected: false
    readonly property bool isLive: liveStation || liveDetected
    Timer {
        interval: 3000
        repeat: true
        running: root.connected && !root.isLive && root.duration > 0
        onTriggered: if (root.duration > 3600 && root.duration - root.timePos < 30) root.liveDetected = true
    }
    readonly property bool canSeek: connected && duration > 0 && !isLive
    // a radio: ⏭ goes to the next live stream for that style
    readonly property bool canGoNext: connected && (playlistPos < playlistCount - 1 || (stationInfo !== null && stationOptions.length > 1))
    readonly property bool canGoPrevious: connected && (playlistPos > 0 || (timePos > 5 && !isLive))
    readonly property bool canRaise: false
    readonly property bool lengthSupported: duration > 0 && !isLive
    readonly property real length: duration
    readonly property real position: timePos
    readonly property bool volumeSupported: connected
    readonly property real volume: mpvVolume / 100

    // Shuffle and repeat (0 = off, 1 = this song, 2 = whole list, same numbers as MprisLoopState)
    readonly property bool shuffleSupported: connected
    property bool shuffle: false
    readonly property bool loopSupported: connected
    property int loopState: 0

    // ---- Queue ----
    // What we know about queued things (mpv only knows a YouTube link's title once it's loaded):
    // { "<file or link>": { title, artist, thumb } }
    property var known: ({})
    function remember(items) {
        const k = Object.assign({}, known);
        for (const it of items)
            if (it && it.src)
                k[it.src] = { title: it.title || "", artist: it.artist || "", thumb: it.thumb || "" };
        known = k;
    }
    // A song as a queue / playlist item: a library song ({ path, title, artist }), a YouTube
    // result ({ id, title, channel, thumb, duration }) or an item already
    function itemOf(x) {
        if (x.src)
            return x;
        if (x.path)
            return { kind: "local", src: x.path, title: x.title, artist: x.artist || "", thumb: "" };
        return { kind: "yt", src: "https://www.youtube.com/watch?v=" + x.id, title: x.title, artist: x.channel || "", thumb: x.thumb || "", duration: x.duration || 0 };
    }

    // Add to the end; nothing playing yet: start with it
    function enqueue(x) {
        const it = itemOf(typeof x === "string" ? { path: x, title: x.split("/").pop() } : x);
        remember([it]);
        if (!connected || isLive)
            playItems("Queue", [it], 0, false);
        else
            send(["loadfile", it.src, "append"]);
    }
    // Right after the current song
    function playNext(x) {
        const it = itemOf(typeof x === "string" ? { path: x, title: x.split("/").pop() } : x);
        remember([it]);
        if (!connected || isLive) {
            playItems("Queue", [it], 0, false);
            return;
        }
        send(["loadfile", it.src, "append"]);
        send(["playlist-move", playlistCount, playlistPos + 1]);
    }
    function jumpTo(index) {
        showSong(index);
        send(["set_property", "playlist-pos", index]);
    }
    function removeAt(index) { send(["playlist-remove", index]); }
    function moveUp(index) { if (index > 0) send(["playlist-move", index, index - 1]); }
    function moveDown(index) { if (index < playlistCount - 1) send(["playlist-move", index + 1, index]); }
    // Drag and drop in the queue: the song at `from` ends up at `to`
    // (mpv's playlist-move puts it *before* the given index)
    function moveTo(from, to) {
        if (from === to || to < 0 || to >= playlistCount)
            return;
        send(["playlist-move", from, to > from ? to + 1 : to]);
    }
    // A queued song → right after the current one
    function moveToNext(index) {
        if (index > playlistPos + 1)
            moveTo(index, playlistPos + 1);
    }
    // Everything after the current song goes
    function clearUpNext() {
        for (let i = playlistCount - 1; i > playlistPos; i--)
            send(["playlist-remove", i]);
    }

    // Play a list of items (a playlist: YouTube links and local files mixed) from one onwards
    function playItems(label, items, index, shuffled) {
        if (!items || items.length === 0)
            return;
        remember(items);
        start(label, shuffled ? "Shuffling…" : "Loading " + items[index].title + "…", items.map(i => i.src), shuffled ? ["--shuffle"] : ["--playlist-start=" + index]);
        if (shuffled)
            shuffle = true;
    }

    function play() { send(["set_property", "pause", false]); }
    function pause() { send(["set_property", "pause", true]); }
    function next() {
        if (stationInfo !== null && stationOptions.length > 1)
            nextStream();
        else {
            showSong(playlistPos + 1);
            send(["playlist-next"]);
        }
    }
    // Next / previous: show that song right away (name, cover, position) from what the queue
    // knows; mpv confirms a moment later
    function showSong(i) {
        const q = queue[i];
        if (!q || isLive)
            return;
        playlistPos = i;
        currentPath = q.file;
        mediaTitle = q.title;
        timePos = 0;
        duration = 0;
    }
    function previous() {
        if (timePos > 5) {
            send(["seek", 0, "absolute"]);
            return;
        }
        showSong(playlistPos - 1);
        send(["playlist-prev"]);
    }
    function seek(offset) { send(["seek", offset, "relative"]); }
    function seekTo(seconds) { send(["seek", seconds, "absolute"]); }
    function setVolume(v) {
        mpvVolume = Math.round(v * 100); // move the slider right away; mpv confirms
        send(["set_property", "volume", mpvVolume]);
    }
    function setShuffle(on) {
        shuffle = on;
        send([on ? "playlist-shuffle" : "playlist-unshuffle"]);
    }
    function setLoop(state) {
        loopState = state;
        send(["set_property", "loop-file", state === 1 ? "inf" : "no"]);
        send(["set_property", "loop-playlist", state === 2 ? "inf" : "no"]);
    }

    // ---- Starting things ----
    // Search YouTube and queue the top 10 results (⏭ skips through them)
    function search(query) {
        if (query.trim() !== "")
            start("Search: " + query.trim(), "Searching “" + query.trim() + "”…", ["ytdl://ytsearch10:" + query.trim()], []);
    }

    // Radio: search a few results and play the first one that is really live right now (the top
    // result is often a 10-hour video, which used to show as "8 h video" and then flip to "live")
    property var pendingStation: null
    property var stationCache: ({}) // { label: { id, title, thumb } }
    property string finderMode: ""  // "play": start what it finds · "refresh": only remember it
    property var cachedTry: null    // station started from memory, until it really plays

    function stream(station, fresh) {
        const c = stationCache[station.label];
        if (c && !fresh) {
            playStation(station, c);
            cachedTry = station;
            cacheCheck.restart();
            findStation(station, "refresh");
            return;
        }
        quitAll(); // the old track stops now, not after the search
        disconnect();
        reset();
        source = station.label + " radio";
        nowLoading = "Tuning in to " + station.label + "…";
        liveStation = true;
        launching = true;
        launchTimeout.restart();
        findStation(station, "play");
    }
    function playStation(station, entry) {
        // live from the start; the direct address when it's fresh (skips asking YouTube), else the
        // link; and the smallest version of the stream (it's only listened to)
        const fresh = entry.url && Date.now() - (entry.urlAt || 0) < 4 * 3600 * 1000;
        // what's known about it (title, cover), whichever address is used
        remember([{ src: entry.url || "", title: entry.title, thumb: entry.thumb }, { src: "https://www.youtube.com/watch?v=" + entry.id, title: entry.title, thumb: entry.thumb }]);
        start(station.label + " radio", "Tuning in to " + station.label + "…",
            [fresh ? entry.url : "https://www.youtube.com/watch?v=" + entry.id],
            fresh ? ["--ytdl=no"] : ["--ytdl-format=bestaudio/worst"], true);
        mediaTitle = cleanTitle(entry.title); // the real name right away (no link flicker)
        thumb = entry.thumb || "";
    }
    // Which station this stream is, from the video id in its address (".../id/<id>.1/..." or
    // "watch?v=<id>"): the label and title then always match what really plays
    function identifyStation() {
        const m = /\/id\/([\w-]{11})|[?&]v=([\w-]{11})/.exec(currentPath);
        const vid = m ? (m[1] || m[2]) : "";
        if (vid === "")
            return;
        for (const label in stationCache) {
            if (stationCache[label].id === vid) {
                source = label + " radio";
                liveStation = true;
                mediaTitle = cleanTitle(stationCache[label].title);
                return;
            }
        }
    }
    onStationCacheChanged: if (connected && currentPath !== "") identifyStation()

    // ⏭ on a radio: the next live stream for that style (remembered as the station's choice)
    function nextStream() {
        const st = stationInfo, cur = stationNow;
        if (!st || !cur)
            return;
        const opts = cur.options || [];
        const i = opts.findIndex(o => o.id === cur.id);
        const n = opts[(i + 1) % opts.length];
        const entry = { id: n.id, title: n.title, thumb: "", options: opts };
        rememberStation(st.label, entry);
        playStation(st, entry);
        const r = addressFinder.createObject(root, { label: st.label, videoId: n.id });
        r.running = true;
    }

    function findStation(station, mode) {
        pendingStation = station;
        finderMode = mode;
        stationFinder.running = false;
        stationFinder.command = ["yt-dlp", "--flat-playlist", "-j", "--no-warnings", "ytsearch8:" + station.query];
        stationFinder.running = true;
    }
    // A remembered stream that has ended doesn't play: then search a fresh one
    Timer {
        id: cacheCheck
        interval: 9000
        onTriggered: {
            const st = root.cachedTry;
            root.cachedTry = null;
            if (st && root.source === st.label + " radio" && root.timePos < 0.5) {
                const c = Object.assign({}, root.stationCache);
                delete c[st.label];
                root.stationCache = c;
                root.stream(st, true);
            }
        }
    }
    Process {
        id: stationFinder
        stdout: StdioCollector {
            onStreamFinished: {
                const st = root.pendingStation;
                if (!st)
                    return;
                root.pendingStation = null;
                let entries = [];
                for (const line of this.text.split("\n")) {
                    try { entries.push(JSON.parse(line)); } catch (e) {}
                }
                // only real live streams (never a 12-hour video); search results often don't say
                // "live", but a live stream has no length
                const options = entries.filter(e => e.live_status === "is_live" || !e.duration).map(e => ({ id: e.id, title: e.title }));
                const chosen = (root.stationCache[st.label] || {}).id;
                // keep the stream you picked with ⏭ while it's still on air
                const live = entries.find(e => e.id === chosen && (e.live_status === "is_live" || !e.duration))
                    || entries.find(e => e.live_status === "is_live") || entries.find(e => !e.duration) || null;
                if (!live) {
                    if (root.finderMode === "play") {
                        root.launching = false;
                        root.nowLoading = "";
                        Quickshell.execDetached(["notify-send", "-a", "Music", "Couldn't tune in", "No " + st.label + " stream found"]);
                    }
                    return;
                }
                const thumbs = live.thumbnails || [];
                const old = root.stationCache[st.label];
                const entry = { id: live.id, title: live.title, thumb: thumbs.length ? thumbs[thumbs.length - 1].url : "", options: options };
                if (old && old.id === live.id && old.url) { // same stream: keep its address
                    entry.url = old.url;
                    entry.urlAt = old.urlAt;
                }
                root.rememberStation(st.label, entry);
                if (root.finderMode === "play")
                    root.playStation(st, entry);
                // its direct address, for an instant start next time
                if (!entry.url || Date.now() - (entry.urlAt || 0) > 2 * 3600 * 1000) {
                    const r = addressFinder.createObject(root, { label: st.label, videoId: live.id });
                    r.running = true;
                }
            }
        }
    }
    function rememberStation(label, entry) {
        stationCache = Object.assign({}, stationCache, { [label]: entry });
        stationsFile.setText(JSON.stringify(stationCache) + "\n");
    }
    Component {
        id: addressFinder
        Process {
            id: af
            property string label
            property string videoId
            command: ["yt-dlp", "-g", "-f", "bestaudio/worst", "--no-warnings", "https://www.youtube.com/watch?v=" + videoId]
            stdout: StdioCollector {
                onStreamFinished: {
                    const url = this.text.trim().split("\n")[0];
                    const e = root.stationCache[af.label];
                    if (url.startsWith("http") && e && e.id === af.videoId)
                        root.rememberStation(af.label, Object.assign({}, e, { url: url, urlAt: Date.now() }));
                }
            }
            onExited: destroy()
        }
    }
    // Opening the Radio tab: look up (in the background, one by one) the stations not remembered
    // yet, or whose address is getting old, so pressing them starts at once
    function warmStations() {
        if (warmer.running)
            return;
        const stale = stations.filter(st => {
            const e = stationCache[st.label];
            return !e || !e.url || Date.now() - (e.urlAt || 0) > 2 * 3600 * 1000;
        });
        if (stale.length === 0)
            return;
        warmer.command = ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/stations.py",
            JSON.stringify(stale.map(st => ({ label: st.label, query: st.query, chosen: (stationCache[st.label] || {}).id || "" })))];
        warmer.running = true;
    }
    Process {
        id: warmer
        stdout: SplitParser {
            onRead: line => {
                try {
                    const e = JSON.parse(line);
                    root.rememberStation(e.label, { id: e.id, title: e.title, thumb: e.thumb, url: e.url, urlAt: e.url ? Date.now() : 0, options: e.options || [] });
                } catch (err) {}
            }
        }
    }

    FileView {
        id: stationsFile
        path: Quickshell.env("HOME") + "/.cache/fuji/stations.json"
        printErrors: false
        onLoaded: {
            try {
                root.stationCache = JSON.parse(text()) || {};
            } catch (e) {}
        }
    }

    function playResult(result) {
        start(result.channel || "YouTube", "Loading " + result.title + "…", ["https://www.youtube.com/watch?v=" + result.id], []);
        mediaTitle = cleanTitle(result.title);
        thumb = result.thumb;
    }

    // Only one built-in player at a time: end every mpv the bar started (also ones it lost track
    // of), and only then launch the next one (pendingLaunch), so the cleanup can't hit the new one
    property var pendingLaunch: null

    function quitAll() {
        send(["quit"]);
        killer.running = false;
        killer.running = true;
    }

    Process {
        id: killer
        command: ["pkill", "-f", "mpv .*--input-ipc-server=" + root.runtimeDir + "/qs-mpv-"]
        onExited: {
            if (root.pendingLaunch) {
                Quickshell.execDetached(root.pendingLaunch);
                root.pendingLaunch = null;
            }
        }
    }

    function stop() {
        pendingLaunch = null;
        quitAll();
        disconnect();
        reset();
        stateFile.setText("{}\n");
    }

    function start(sourceLabel, loadingText, targets, extra, live) {
        disconnect();
        reset();
        source = sourceLabel;
        nowLoading = loadingText;
        liveStation = live === true;
        socketPath = runtimeDir + "/qs-mpv-" + Date.now() + ".sock";
        saveState();
        // Its own process (not a child of the bar), so reloading the bar doesn't stop the music.
        // Launched once the old one is gone (killer). try_ytdl_first: YouTube links go straight to yt-dlp.
        pendingLaunch = ["mpv", "--no-video", "--vo=null", "--hwdec=no", "--idle=no", "--force-window=no", "--ytdl-format=bestaudio/best",
            "--script-opts=ytdl_hook-try_ytdl_first=yes", "--prefetch-playlist=yes", "--volume=" + Math.round(mpvVolume),
            "--input-ipc-server=" + socketPath].concat(extra).concat(targets);
        quitAll(); // ends the previous player(s), then launches this one
        launching = true;
        launchTimeout.restart();
    }

    function disconnect() {
        connected = false;
        launching = false;
        dropSocket();
    }

    function reset() {
        nowLoading = "";
        mediaTitle = "";
        thumb = "";
        source = "";
        liveStation = false;
        liveDetected = false;
        currentPath = "";
        paused = false;
        timePos = 0;
        duration = 0;
        playlistPos = 0;
        playlistCount = 1;
        queue = [];
        shuffle = false;
        loopState = 0;
    }

    // Loading a stream can take a while, but not forever
    Timer {
        id: launchTimeout
        interval: 20000
        onTriggered: {
            if (root.launching && !root.connected) {
                root.disconnect();
                root.reset();
                Quickshell.execDetached(["notify-send", "-a", "Music", "-i", "dialog-error", "Couldn't start playback", "Check your connection and try again"]);
            }
        }
    }

    // ---- IPC ----
    // Quickshell's Socket never retries after one failed attempt, so: wait until mpv's socket file
    // exists, then connect with a fresh Socket; throw away any that fails and try again.
    property var sock: null
    property int sockAge: 0 // retry ticks since this Socket was created

    function send(cmd) {
        if (sock && sock.connected) {
            sock.write(JSON.stringify({ command: cmd }) + "\n");
            sock.flush();
        }
    }

    function dropSocket() {
        if (sock) {
            const old = sock;
            sock = null;
            old.connected = false;
            old.destroy();
        }
    }

    Process {
        id: socketCheck
        command: ["test", "-S", root.socketPath]
        onExited: code => {
            if (code === 0 && !root.sock && root.socketPath !== "") {
                root.sockAge = 0;
                root.sock = sockComp.createObject(root, { path: root.socketPath });
                root.sock.connected = true;
            }
        }
    }

    Component {
        id: sockComp

        Socket {
            onConnectedChanged: {
            if (connected) {
                const watch = ["media-title", "pause", "duration", "volume", "playlist-pos", "playlist-count", "path", "loop-file", "loop-playlist", "playlist"];
                watch.forEach((p, i) => root.send(["observe_property", i + 1, p]));
                // Ping: the reply proves mpv is really there
                write(JSON.stringify({ command: ["get_property", "mpv-version"], request_id: 99 }) + "\n");
                flush();
            } else if (root.connected && root.sock === this) {
                // mpv went away (finished, or quit from elsewhere)
                root.connected = false;
                root.dropSocket();
                root.reset();
            }
        }

        parser: SplitParser {
            onRead: line => {
                let m;
                try {
                    m = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (m.request_id === 99) {
                    root.connected = true;
                    root.launching = false;
                    if (root.probing && root.source === "") { // re-attached after a reload
                        root.source = root.savedSource;
                        root.liveStation = root.savedLive;
                        if (root.mediaTitle === "")
                            root.mediaTitle = root.savedTitle;
                        if (root.thumb === "")
                            root.thumb = root.savedThumb;
                        root.known = Object.assign({}, root.savedKnown, root.known);
                    }
                    root.probing = false;
                } else if (m.request_id === 100 && m.data !== undefined) {
                    root.timePos = m.data || 0;
                } else if (m.event === "property-change") {
                    switch (m.name) {
                    case "media-title": {
                        const t = root.cleanTitle(m.data);
                        // (a direct stream address has no title, only its file name: keep the real one)
                        if (t !== "" && !/\.(m3u8|mpd|ts|m4s)$/i.test(t)) {
                            root.mediaTitle = t;
                            root.nowLoading = "";
                        }
                        break;
                    }
                    case "playlist":
                        root.queue = (m.data || []).map(e => {
                            const k = root.known[e.filename] || {};
                            return {
                                title: root.cleanTitle(e.title) || k.title || String(e.filename || "").split("/").pop().replace(/\.[^.]+$/, ""),
                                artist: k.artist || "",
                                thumb: k.thumb || "",
                                file: e.filename || "",
                                current: e.current === true || e.playing === true
                            };
                        });
                        break;
                    case "pause": root.paused = m.data === true; break;
                    case "duration": root.duration = m.data || 0; break;
                    case "volume": root.mpvVolume = m.data || 0; break;
                    case "playlist-pos": root.playlistPos = m.data >= 0 ? m.data : 0; break;
                    case "playlist-count": root.playlistCount = m.data || 1; break;
                    case "path": root.currentPath = m.data || ""; break;
                    case "loop-file": if (m.data === "inf" || m.data === true) root.loopState = 1; else if (root.loopState === 1) root.loopState = 0; break;
                    case "loop-playlist": if (m.data === "inf" || m.data === true) root.loopState = 2; else if (root.loopState === 2) root.loopState = 0; break;
                    }
                }
            }
        }
    }

    }

    // Connect (and keep retrying) until mpv answers: it creates its socket a moment after starting
    Timer {
        interval: 250
        repeat: true
        running: (root.launching || root.probing) && !root.connected && root.socketPath !== ""
        onTriggered: {
            if (!root.sock) {
                socketCheck.running = true;
            } else if (++root.sockAge > 4) {
                root.dropSocket(); // connected to nothing (e.g. a stale socket file): start over
            }
        }
    }

    // After a (re)load, look for a player that's still running for ~2 s, then give up
    Timer {
        running: root.probing
        interval: 2000
        onTriggered: {
            if (!root.connected) {
                root.probing = false;
                root.dropSocket();
                root.socketPath = "";
            }
        }
    }

    // Position, once a second while playing
    Timer {
        running: root.connected && !root.paused
        repeat: true
        interval: 1000
        onTriggered: {
            if (!root.sock)
                return;
            root.sock.write(JSON.stringify({ command: ["get_property", "time-pos"], request_id: 100 }) + "\n");
            root.sock.flush();
        }
    }

    // What's playing, remembered across bar reloads (title and cover too: a direct stream address
    // has neither)
    property string savedSource: ""
    property bool savedLive: false
    property string savedTitle: ""
    property string savedThumb: ""
    property var savedKnown: ({})
    function saveState() {
        if (socketPath !== "")
            stateFile.setText(JSON.stringify({ source: source, socket: socketPath, live: liveStation, title: mediaTitle, thumb: thumb, known: known }) + "\n");
    }
    onMediaTitleChanged: if (connected) saveLater.restart()
    onThumbChanged: if (connected) saveLater.restart()
    Timer { id: saveLater; interval: 500; onTriggered: root.saveState() }
    FileView {
        id: stateFile
        path: root.runtimeDir + "/qs-player.json"
        printErrors: false // not there when nothing played yet
        onLoaded: {
            try {
                const st = JSON.parse(text());
                root.savedSource = st.source || "";
                root.savedLive = st.live === true;
                root.savedTitle = st.title || "";
                root.savedThumb = st.thumb || "";
                root.savedKnown = st.known || {};
                if (st.socket && root.probing && root.socketPath === "")
                    root.socketPath = st.socket;
            } catch (e) {}
        }
    }

    // Which stream a radio search picked: its thumbnail
    function resolve(query) {
        resolver.command = ["yt-dlp", "--flat-playlist", "-j", "--no-warnings", "ytsearch1:" + query];
        resolver.running = true;
    }

    Process {
        id: resolver
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text.split("\n")[0]);
                    const thumbs = d.thumbnails || [];
                    if (thumbs.length > 0 && root.thumb === "")
                        root.thumb = thumbs[thumbs.length - 1].url;
                } catch (e) {}
            }
        }
    }

    // ---- My Music: ~/Music as a library of folders ----
    readonly property string musicDir: Quickshell.env("HOME") + "/Music"
    property var library: []       // [{ path, folder, title, artist }] sorted by folder, artist, title
    property var saving: ({})      // YouTube id -> true while downloading into My Music

    // Folders with their song counts: [{ name, count }]
    readonly property var folders: {
        const counts = {};
        for (const t of library)
            counts[t.folder] = (counts[t.folder] || 0) + 1;
        return Object.keys(counts).sort((a, b) => a.localeCompare(b)).map(n => ({ name: n, count: counts[n] }));
    }

    function songsIn(folder) {
        return folder === "" ? library : library.filter(t => t.folder === folder);
    }

    // (opening Library asks for a rescan: at most every 30 s, and nothing changes unless files did)
    property real scannedAt: 0
    function scanLibrary() {
        if (Date.now() - scannedAt < 30000 || scanner.running)
            return;
        scannedAt = Date.now();
        scanner.running = true;
    }
    // the folder of the song playing now (worked out once, not per folder row)
    readonly property string currentFolder: {
        if (!running || currentPath === "" || !currentPath.startsWith("/"))
            return "";
        const t = library.find(x => x.path === currentPath);
        return t ? t.folder : "";
    }
    property string libraryKey: ""

    // Play a folder ("" = all songs) from a given song onwards, or shuffled
    function playFolder(folder, index) {
        const songs = songsIn(folder);
        if (songs.length === 0)
            return;
        start(folder === "" ? "My Music" : folder, "Loading " + songs[index].title + "…", songs.map(t => t.path), ["--playlist-start=" + index]);
    }

    function shuffleFolder(folder) {
        const songs = songsIn(folder);
        if (songs.length === 0)
            return;
        start((folder === "" ? "My Music" : folder) + " · shuffle", "Shuffling…", songs.map(t => t.path), ["--shuffle"]);
        shuffle = true;
    }

    // Play a list of library songs (e.g. My Music search results) from one of them onwards
    function playSongs(label, songs, index, shuffled) {
        if (songs.length === 0)
            return;
        start(label, shuffled ? "Shuffling…" : "Loading " + songs[index].title + "…", songs.map(t => t.path), shuffled ? ["--shuffle"] : ["--playlist-start=" + index]);
        if (shuffled)
            shuffle = true;
    }

    // Songs whose title, artist or folder contain every word typed (any order, any case)
    function searchLibrary(query) {
        const words = query.toLowerCase().split(/\s+/).filter(w => w);
        if (words.length === 0)
            return [];
        return library.filter(t => {
            const hay = (t.title + " " + t.artist + " " + t.folder).toLowerCase();
            return words.every(w => hay.includes(w));
        });
    }

    function playLibrary(index) {
        playFolder("", index);
    }

    function shuffleMusic() {
        shuffleFolder("");
    }

    // ---- Downloads: search results → ~/Music/Fuji Music as MP3 with cover art and tags ----
    // saving[id] = { state: "downloading" | "converting" | "done" | "failed", percent, error }
    readonly property string downloadDir: musicDir + "/Fuji Music"
    property var downloads: ({}) // id -> downloader process (to cancel)

    function setSaving(id, value) {
        const s = Object.assign({}, saving);
        if (value === null)
            delete s[id];
        else
            s[id] = value;
        saving = s;
    }

    // Click again while downloading = cancel
    function save(result) {
        const busy = saving[result.id];
        if (busy && (busy.state === "downloading" || busy.state === "converting")) {
            const p = downloads[result.id];
            if (p)
                p.cancelled = true, p.signal(15);
            return;
        }
        setSaving(result.id, { state: "downloading", percent: 0, error: "" });
        const proc = downloader.createObject(root, { videoId: result.id, title: result.title });
        const d = Object.assign({}, downloads);
        d[result.id] = proc;
        downloads = d;
        proc.running = true;
    }

    Component {
        id: downloader
        Process {
            id: dl
            property string videoId
            property string title
            property bool cancelled: false
            property string lastError: ""
            property string file: ""
            // File named after the (cleaned) video title, e.g. "Daft Punk - Get Lucky ft. Pharrell Williams.mp3".
            // --newline + a progress template: one parseable line per update (and the output is read,
            // so yt-dlp never blocks on a full pipe — that was the endless spinner).
            command: ["sh", "-c", 'mkdir -p "$1" && shift && exec yt-dlp "$@"', "sh", root.downloadDir,
                "-x", "--audio-format", "mp3", "--audio-quality", "0", "--embed-thumbnail", "--embed-metadata",
                "--no-playlist", "--no-warnings", "--newline", "--no-colors",
                "--progress-template", "download:FUJI %(progress._percent_str)s",
                "--replace-in-metadata", "title", "\\s*[\\(\\[][^\\)\\]]*(Official|Lyric|Audio|Video|Visualizer|HD|4K|MV)[^\\)\\]]*[\\)\\]]", "",
                "--print", "after_move:FUJIFILE %(filepath)s",
                "-P", root.downloadDir, "-o", "%(title)s.%(ext)s", "https://www.youtube.com/watch?v=" + videoId]
            stdout: SplitParser {
                onRead: line => {
                    if (line.startsWith("FUJIFILE ")) {
                        dl.file = line.slice(9).trim();
                        return;
                    }
                    const m = line.match(/^FUJI\s+([\d.]+)%/);
                    if (m)
                        root.setSaving(dl.videoId, { state: "downloading", percent: parseFloat(m[1]) / 100, error: "" });
                    else if (/^\[(ExtractAudio|Metadata|EmbedThumbnail|ThumbnailsConvertor)\]/.test(line))
                        root.setSaving(dl.videoId, { state: "converting", percent: 1, error: "" });
                }
            }
            stderr: SplitParser {
                onRead: line => { if (/ERROR/.test(line)) dl.lastError = line.replace(/^ERROR:\s*(\[[^\]]*\]\s*)?/, ""); }
            }
            onExited: code => {
                const ok = code === 0 && !dl.cancelled;
                root.setSaving(dl.videoId, dl.cancelled ? null : { state: ok ? "done" : "failed", percent: 1, error: dl.lastError });
                // Click the notification: Dolphin with the song selected ("Play" plays it right away)
                if (ok)
                    Quickshell.execDetached(["sh", "-c", 'a=$(timeout 600 notify-send -a Music -i folder-music -A default="Show in folder" -A play=Play "Saved to Fuji Music" "$2"); '
                        + 'case "$a" in default) ' + Settings.apps.files + ' --select "$1" 2>/dev/null || xdg-open "$(dirname "$1")" ;; play) qs ipc call music playFile "$1" ;; esac',
                        "sh", dl.file || root.downloadDir, dl.title]);
                else if (!dl.cancelled)
                    Quickshell.execDetached(["notify-send", "-a", "Music", "-i", "folder-music", "Couldn't download", dl.title + (dl.lastError ? "\n" + dl.lastError : "")]);
                const d = Object.assign({}, root.downloads);
                delete d[dl.videoId];
                root.downloads = d;
                if (ok)
                    root.scanLibrary();
                clearLater.createObject(root, { videoId: dl.videoId }).start();
                dl.destroy();
            }
        }
    }
    // The ✓ / ✗ stays for a few seconds, then the button is back to normal
    Component {
        id: clearLater
        Timer {
            property string videoId
            interval: 6000
            onTriggered: {
                const s = root.saving[videoId];
                if (s && (s.state === "done" || s.state === "failed"))
                    root.setSaving(videoId, null);
                destroy();
            }
        }
    }

    Process {
        id: scanner
        // (not "._*": macOS's metadata files that come along with music copied from a Mac)
        command: ["sh", "-c", `mkdir -p "$1"; find -L "$1" -type f ! -name '._*' \\( -iname '*.mp3' -o -iname '*.flac' -o -iname '*.ogg' -o -iname '*.opus' -o -iname '*.m4a' -o -iname '*.wav' -o -iname '*.aac' \\)`, "sh", root.musicDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const paths = this.text.trim().split("\n").filter(p => p !== "").sort();
                const key = "v2:" + paths.length + ":" + paths.join("|").length + ":" + (paths[0] || "") + (paths[paths.length - 1] || ""); // (v2: names are cleaned)
                if (key === root.libraryKey)
                    return; // same files as before: keep everything as it is (no re-sort, no redraw)
                root.libraryKey = key;
                const tracks = paths.map(path => {
                    // a readable name from the file name: "_" → spaces, no "01 - " track numbers, single spaces
                    const name = path.split("/").pop().replace(/\.[^.]+$/, "").replace(/_/g, " ")
                        .replace(/^\s*\d{1,3}\s*[-.)]\s+/, "").replace(/\s+/g, " ").trim();
                    const folder = path.split("/").slice(-2, -1)[0];
                    const dash = name.indexOf(" - ");
                    return dash > 0
                        ? { path: path, folder: folder, artist: name.slice(0, dash).trim(), title: name.slice(dash + 3).trim() }
                        : { path: path, folder: folder, artist: "", title: name };
                });
                tracks.sort((a, b) => a.folder.localeCompare(b.folder) || (a.artist || "~").localeCompare(b.artist || "~") || a.title.localeCompare(b.title));
                root.library = tracks;
            }
        }
    }

    // Old players' sockets nobody listens on any more (each playback makes a new one)
    Process {
        id: sweep
        command: ["sh", "-c", `for s in "$XDG_RUNTIME_DIR"/qs-mpv-*.sock; do
            [ -S "$s" ] && ! socat -u OPEN:/dev/null "UNIX-CONNECT:$s" 2>/dev/null && rm -f "$s"; done; true`]
    }

    Component.onCompleted: {
        scanLibrary();
        sweep.running = true;
    }

    // ---- YouTube search results (yt-dlp) for the media panel ----
    property var results: []   // [{ id, title, channel, duration, thumb }]
    property bool searching: false

    function find(query) {
        const q = query.trim();
        if (q === "")
            return;
        searching = true;
        finder.command = ["yt-dlp", "--flat-playlist", "-j", "--no-warnings", "ytsearch8:" + q];
        finder.running = true;
    }

    Process {
        id: finder
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of this.text.split("\n")) {
                    try {
                        const d = JSON.parse(line);
                        const thumbs = d.thumbnails || [];
                        out.push({
                            id: d.id,
                            title: d.title || "",
                            channel: d.channel || d.uploader || "",
                            duration: d.duration || 0,
                            thumb: thumbs.length > 0 ? thumbs[thumbs.length - 1].url : ""
                        });
                    } catch (e) {}
                }
                root.results = out;
                root.searching = false;
            }
        }
    }

    // `qs ipc call music radio classical` / search / toggle / volume / next / stop / status
    IpcHandler {
        target: "music"
        function radio(name: string): void {
            const st = root.stations.find(s => s.label.toLowerCase().includes(name.toLowerCase()));
            if (st)
                root.stream(st);
        }
        function search(query: string): void {
            root.search(query);
        }
        function playFolder(folder: string): void {
            root.playFolder(folder, 0);
        }
        function toggle(): void {
            root.paused ? root.play() : root.pause();
        }
        function volume(percent: int): void {
            root.setVolume(percent / 100);
        }
        function next(): void {
            root.next();
        }
        function stop(): void {
            root.stop();
        }
        function playFile(path: string): void {
            root.start("Fuji Music", "Loading…", [path], []);
        }
        // Download a YouTube video's audio into ~/Music/Fuji Music (id or URL)
        function download(idOrUrl: string, title: string): void {
            const m = idOrUrl.match(/(?:v=|youtu\.be\/)([\w-]{11})/);
            root.save({ id: m ? m[1] : idOrUrl, title: title || idOrUrl });
        }
        function downloads(): string {
            return JSON.stringify(root.saving);
        }
        function status(): string {
            return JSON.stringify({ running: root.running, connected: root.connected, source: root.source, title: root.trackTitle,
                paused: root.paused, volume: Math.round(root.mpvVolume), file: root.currentPath.split("/").pop(),
                pos: Math.round(root.timePos), duration: Math.round(root.duration), shuffle: root.shuffle, loop: root.loopState });
        }
    }
}
