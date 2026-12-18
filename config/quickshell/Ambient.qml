pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Nature sounds to mix (rain, a train in the rain, a fire, a forest…): each one is its own small
// looping mpv in the background, with its own volume, under one master volume.
// The first time a sound plays it streams from YouTube; meanwhile a 10-minute piece of it is saved
// to ~/.local/share/fuji/ambient (scripts/ambient.sh), so after that it starts at once, offline.
// The mpvs are separate processes: they keep playing when the bar reloads. The mix is saved in
// ~/.config/fuji/ambient.json.
Singleton {
    id: root

    readonly property var sounds: [
        { id: "rain", label: "Rain", icon: "rainy", query: "gentle rain sounds for sleeping no thunder" },
        { id: "storm", label: "Thunder", icon: "thunderstorm", query: "thunderstorm sounds for sleeping" },
        { id: "train", label: "Train", icon: "train", query: "train journey ambience sound inside train" },
        { id: "fire", label: "Fireplace", icon: "local_fire_department", query: "crackling fireplace sounds" },
        { id: "forest", label: "Forest", icon: "forest", query: "forest birds ambience sounds" },
        { id: "waves", label: "Waves", icon: "waves", query: "ocean waves sounds relaxing" },
        { id: "wind", label: "Wind", icon: "air", query: "wind sounds for sleeping" },
        { id: "stream", label: "Stream", icon: "water", query: "forest river stream sounds" },
        { id: "night", label: "Night", icon: "bedtime", query: "night crickets ambience sounds" },
        { id: "cafe", label: "Café", icon: "local_cafe", query: "coffee shop ambience sounds" }
    ]
    readonly property var presets: [
        { label: "Cozy cabin", mix: { fire: 0.7, rain: 0.4 } },
        { label: "Rainy café", mix: { cafe: 0.6, rain: 0.45 } },
        { label: "Ocean breeze", mix: { waves: 0.7, wind: 0.25 } },
        { label: "Forest morning", mix: { forest: 0.7, stream: 0.4 } },
        { label: "Summer night", mix: { night: 0.6, stream: 0.3 } },
        { label: "Thunderstorm", mix: { storm: 0.6, rain: 0.6 } },
        { label: "Campfire", mix: { fire: 0.7, night: 0.4, wind: 0.2 } },
        { label: "Mountain stream", mix: { stream: 0.7, wind: 0.3, forest: 0.3 } },
        { label: "Beach", mix: { waves: 0.8 } },
        { label: "Sleep", mix: { rain: 0.5, wind: 0.2 } }
    ]

    property real master: 0.5
    property var levels: ({})   // { id: 0..1 } volume of each sound (kept when it's off)
    property var playing: ({})  // { id: true } sounds on
    property var cached: ({})   // { id: true } saved on this computer
    property var fetching: ({}) // { id: true } being saved right now
    readonly property bool active: Object.keys(playing).some(k => playing[k])
    property var startedAt: ({}) // { id: ms } when its mpv was started
    property var retries: ({})   // { id: n } restarts after it stopped by itself
    property bool paused: false // all sounds on hold (play / pause key), they keep their place
    readonly property bool audible: active && !paused
    readonly property int count: Object.keys(playing).filter(k => playing[k]).length

    readonly property string dir: Quickshell.env("HOME") + "/.local/share/fuji/ambient"
    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string script: Quickshell.env("HOME") + "/.config/quickshell/scripts/ambient.sh"

    function level(id) {
        return levels[id] !== undefined ? levels[id] : 0.5;
    }
    function socket(id) {
        return runtime + "/fuji-ambient-" + id + ".sock";
    }
    // 50% sound × 50% "All sounds" = a calm level (mpv at 40); both up = up to 120
    function mpvVolume(id) {
        return Math.round(Math.min(120, 160 * level(id) * master));
    }
    function sound(id) {
        return sounds.find(s => s.id === id);
    }

    function set(map, id, value) {
        const m = Object.assign({}, map);
        if (value)
            m[id] = value;
        else
            delete m[id];
        return m;
    }

    function start(id) {
        const s = sound(id);
        if (!s)
            return;
        if (paused)
            resumeAll(); // a new sound while on hold: everything plays again
        const src = cached[id] ? dir + "/" + id + ".opus" : "ytdl://ytsearch1:" + s.query;
        startedAt = Object.assign({}, startedAt, { [id]: Date.now() });
        Quickshell.execDetached(["mpv", "--no-video", "--vo=null", "--force-window=no", "--idle=no", "--loop-file=inf",
            "--ytdl-format=bestaudio/best", "--volume-max=150", "--volume=" + mpvVolume(id), "--title=fuji-ambient-" + id,
            "--input-ipc-server=" + socket(id), src]);
        playing = set(playing, id, true);
        Qt.callLater(rememberMix);
        if (!cached[id] && !fetching[id] && !toFetch.includes(id)) {
            toFetch = [id].concat(toFetch);
            fetchNext();
        }
        save();
    }
    function stop(id) {
        retries = set(retries, id, 0);
        send(id, ["quit"]);
        Quickshell.execDetached(["sh", "-c", "sleep 1; pkill -f -- \"--input-ipc-server=$1\" || true", "sh", socket(id)]);
        playing = set(playing, id, false);
        // a stopped sound starts at the default (50%) next time
        const l = Object.assign({}, levels);
        delete l[id];
        levels = l;
        if (!active)
            paused = false;
        save();
    }
    function toggle(id) {
        playing[id] ? stop(id) : start(id);
    }
    function stopAll() {
        rememberMix();
        for (const id of Object.keys(playing))
            stop(id);
        paused = false;
    }
    // The sounds that played last (for "play my sounds again"), kept in ambient.json
    property var lastMix: []
    function rememberMix() {
        const on = Object.keys(playing).filter(k => playing[k]);
        if (on.length > 0) {
            lastMix = on;
            save();
        }
    }
    // One switch for all (right click on the bar's player): playing → pause; paused → play on;
    // nothing on → the last mix again (or Cozy cabin the first time)
    function quickToggle() {
        if (audible) {
            pauseAll();
        } else if (paused) {
            resumeAll();
        } else if (lastMix.length > 0) {
            for (const id of lastMix)
                start(id);
        } else {
            togglePreset(presets[0]);
        }
    }
    function pauseAll() {
        for (const id of Object.keys(playing))
            send(id, ["set_property", "pause", true]);
        paused = active;
    }
    function resumeAll() {
        for (const id of Object.keys(playing))
            send(id, ["set_property", "pause", false]);
        paused = false;
    }
    function setLevel(id, v) {
        v = Math.round(v * 100) / 100; // whole percent: 50%, not 49.6
        levels = Object.assign({}, levels, { [id]: v });
        if (playing[id])
            send(id, ["set_property", "volume", mpvVolume(id)]);
        saveLater.restart();
    }
    function setMaster(v) {
        master = Math.round(v * 100) / 100;
        for (const id of Object.keys(playing))
            send(id, ["set_property", "volume", mpvVolume(id)]);
        saveLater.restart();
    }
    // A preset is "on" when exactly its sounds play
    function presetOn(p) {
        const ids = Object.keys(p.mix);
        const on = Object.keys(playing).filter(k => playing[k]);
        return on.length === ids.length && ids.every(id => playing[id]);
    }
    // Click a preset: it plays; click it again: its sounds stop and go back to the default 50%
    function togglePreset(p) {
        if (!presetOn(p)) {
            applyPreset(p);
            return;
        }
        const l = Object.assign({}, levels);
        for (const id of Object.keys(p.mix)) {
            stop(id);
            delete l[id]; // back to the default (50%)
        }
        levels = l;
        save();
    }
    function applyPreset(p) {
        for (const s of sounds)
            if (playing[s.id] && p.mix[s.id] === undefined)
                stop(s.id);
        for (const id of Object.keys(p.mix)) {
            levels = Object.assign({}, levels, { [id]: p.mix[id] });
            playing[id] ? send(id, ["set_property", "volume", mpvVolume(id)]) : start(id);
        }
        save();
    }

    // One JSON command to a sound's mpv
    function send(id, cmd) {
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" | socat -t 1 - \"UNIX-CONNECT:$2\" >/dev/null 2>&1",
            "sh", JSON.stringify({ command: cmd }), socket(id)]);
    }

    function save() {
        stateFile.setText(JSON.stringify({ master: master, levels: levels, last: lastMix }) + "\n");
    }
    Timer { id: saveLater; interval: 600; onTriggered: root.save() }

    // All sounds are saved on this computer (they then start at once and never depend on a
    // stream): the missing ones download in the background, one at a time, when the bar starts
    property var toFetch: []
    function ensureAll() {
        toFetch = sounds.filter(s => !cached[s.id] && !fetching[s.id]).map(s => s.id);
        fetchNext();
    }
    function fetchNext() {
        if (toFetch.length === 0 || Object.keys(fetching).some(k => fetching[k]))
            return;
        const id = toFetch[0];
        toFetch = toFetch.slice(1);
        const s = sound(id);
        fetching = set(fetching, id, true);
        const f = fetcher.createObject(root, { soundId: id, command: ["bash", script, "fetch", id, s.query, dir] });
        f.running = true;
    }

    // Health check: a sound marked as playing whose mpv isn't running any more (a stream that
    // dropped…) is started again, twice at most; after that it shows as off instead of pretending
    Timer {
        running: root.active
        interval: 4000
        repeat: true
        onTriggered: if (!health.running) health.running = true
    }
    Process {
        id: health
        command: ["sh", "-c", "pgrep -af -- '--title=[f]uji-ambient-' | sed -n 's/.*--title=fuji-ambient-\\([a-z][a-z]*\\).*/\\1/p'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const alive = this.text.trim().split("\n").filter(x => x);
                for (const id of Object.keys(root.playing)) {
                    if (!root.playing[id] || alive.includes(id) || Date.now() - (root.startedAt[id] || 0) < 12000)
                        continue;
                    const n = root.retries[id] || 0;
                    if (n < 2) {
                        root.retries = Object.assign({}, root.retries, { [id]: n + 1 });
                        root.playing = root.set(root.playing, id, false);
                        root.start(id);
                    } else {
                        root.retries = root.set(root.retries, id, 0);
                        root.playing = root.set(root.playing, id, false);
                        root.save();
                    }
                }
            }
        }
    }

    // Saving a sound for offline use (one per sound)
    Component {
        id: fetcher
        Process {
            property string soundId
            onExited: code => {
                root.fetching = root.set(root.fetching, soundId, false);
                if (code === 0)
                    root.cached = root.set(root.cached, soundId, true);
                root.fetchNext();
                destroy();
            }
        }
    }

    // Which sounds are saved, and which are already playing (after a reload of the bar)
    Process {
        id: scan
        running: true
        command: ["sh", "-c", `ls "$1" 2>/dev/null | sed -n 's/\\.opus$//p' | sed 's/^/C /'; pgrep -af -- '--title=[f]uji-ambient-' | sed -n 's/.*--title=fuji-ambient-\\([a-z][a-z]*\\).*/P \\1/p'`, "sh", root.dir]
        stdout: StdioCollector {
            onStreamFinished: {
                const c = {}, p = {};
                for (const line of this.text.trim().split("\n")) {
                    if (line.startsWith("C "))
                        c[line.slice(2)] = true;
                    else if (line.startsWith("P "))
                        p[line.slice(2)] = true;
                }
                root.cached = c;
                root.playing = p;
                // sounds already playing (after a reload) get today's volume rule too
                for (const id of Object.keys(p))
                    root.send(id, ["set_property", "volume", root.mpvVolume(id)]);
                root.ensureAll();
            }
        }
    }

    FileView {
        id: stateFile
        path: Quickshell.env("HOME") + "/.config/fuji/ambient.json"
        printErrors: false
        onLoaded: {
            try {
                const v = JSON.parse(text());
                root.master = v.master !== undefined ? v.master : 0.5;
                root.levels = v.levels || {};
                root.lastMix = v.last || [];
            } catch (e) {}
        }
    }

    IpcHandler {
        target: "ambient"
        function toggle(id: string): void { root.toggle(id); }
        function stopAll(): void { root.stopAll(); }
        function quickToggle(): void { root.quickToggle(); }
        function playing(): string { return Object.keys(root.playing).join(" "); }
    }
}
