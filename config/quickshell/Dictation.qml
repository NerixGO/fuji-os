pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Offline dictation: record the mic, transcribe with whisper.cpp, type the text into the focused
// app (or copy it). Super+D or the bar's mic toggles it.
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/quickshell/scripts/dictate.sh"
    readonly property string wav: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-dictation.wav"

    readonly property var languages: [
        { code: "auto", label: "Auto" },
        { code: "en", label: "English" },
        { code: "uk", label: "Українська" },
        { code: "ru", label: "Русский" },
        { code: "it", label: "Italiano" },
        { code: "de", label: "Deutsch" },
        { code: "fr", label: "Français" },
        { code: "es", label: "Español" },
        { code: "pl", label: "Polski" }
    ]
    readonly property var models: [
        { id: "base", label: "Fast", size: 142, note: "Quickest, less accurate" },
        { id: "small", label: "Balanced", size: 466, note: "Good accuracy, still quick" },
        { id: "large-v3-turbo-q5_0", label: "Accurate", size: 547, note: "Best, especially for Ukrainian and Russian" }
    ]

    property string phase: "idle" // idle / listening / transcribing / done / error
    property string language: "auto"
    property string model: "large-v3-turbo-q5_0"
    property bool typeIntoApp: true
    property var installed: []
    property string downloading: ""
    property real downloadedMB: 0
    property string lastText: ""
    property string error: ""
    property var history: []   // last transcripts, newest first
    property int seconds: 0
    property bool cancelled: false

    readonly property bool modelReady: installed.includes(model)

    // `qs ipc call dictation toggle` (Spotlight uses it)
    IpcHandler {
        target: "dictation"
        function toggle(): void { root.toggle(); }
    }

    function toggle() {
        if (phase === "listening")
            stop();
        else if (phase !== "transcribing")
            start();
    }

    function start() {
        if (!modelReady) {
            phase = "error";
            error = downloading !== "" ? "Model still downloading…" : "Download a speech model first (right click the mic)";
            hideLater.restart();
            return;
        }
        error = "";
        cancelled = false;
        seconds = 0;
        phase = "listening";
        recorder.running = true;
    }

    function stop() {
        if (recorder.running)
            recorder.signal(2); // SIGINT: pw-record finishes the file
    }

    function cancel() {
        cancelled = true;
        stop();
        if (!recorder.running)
            phase = "idle";
    }

    function save() {
        settingsFile.setText(JSON.stringify({ language: language, model: model, typeIntoApp: typeIntoApp }) + "\n");
    }

    function download(id) {
        downloading = id;
        downloadedMB = 0;
        downloader.command = ["bash", script, "download", id];
        downloader.running = true;
    }

    Process {
        id: recorder
        command: ["pw-record", "--rate", "16000", "--channels", "1", "--format", "s16", root.wav]
        onExited: {
            if (root.cancelled || root.seconds < 1) {
                root.phase = "idle";
                return;
            }
            root.phase = "transcribing";
            transcriber.command = ["bash", root.script, "transcribe", root.wav, root.language, root.model];
            transcriber.running = true;
        }
    }

    Timer {
        running: root.phase === "listening"
        repeat: true
        interval: 1000
        onTriggered: {
            root.seconds += 1;
            if (root.seconds >= 180) // safety limit: 3 minutes
                root.stop();
        }
    }

    Process {
        id: transcriber
        stdout: StdioCollector {
            onStreamFinished: {
                const text = this.text.trim();
                if (text === "") {
                    root.phase = "error";
                    root.error = root.error || "Didn't catch that. Try again a bit louder or closer";
                } else {
                    root.lastText = text;
                    root.history = [text].concat(root.history).slice(0, 6);
                    if (root.typeIntoApp)
                        Quickshell.execDetached(["bash", root.script, "type", text]);
                    else
                        Quickshell.execDetached(["wl-copy", text]);
                    root.phase = "done";
                }
                hideLater.restart();
            }
        }
        stderr: StdioCollector {
            onStreamFinished: if (this.text.trim() !== "") root.error = this.text.trim()
        }
    }

    Timer {
        id: hideLater
        interval: 1800
        onTriggered: if (root.phase === "done" || root.phase === "error") root.phase = "idle"
    }

    // ---- Models ----
    Process {
        id: listModels
        running: true
        command: ["bash", root.script, "models"]
        stdout: StdioCollector {
            onStreamFinished: root.installed = this.text.trim().split("\n").filter(s => s !== "")
        }
    }

    Process {
        id: downloader
        onExited: {
            root.downloading = "";
            listModels.running = true;
        }
    }

    // Download progress: size of the partial file
    Timer {
        running: root.downloading !== ""
        repeat: true
        interval: 700
        onTriggered: sizeCheck.running = true
    }

    Process {
        id: sizeCheck
        command: ["sh", "-c", `stat -c %s "$HOME/.local/share/whisper/ggml-${root.downloading}.bin.part" 2>/dev/null || echo 0`]
        stdout: StdioCollector {
            onStreamFinished: root.downloadedMB = parseInt(this.text) / 1048576
        }
    }

    FileView {
        id: settingsFile
        path: Quickshell.env("HOME") + "/.config/quickshell/dictation.json"
        onLoaded: {
            try {
                const s = JSON.parse(text());
                root.language = s.language || root.language;
                root.model = s.model || root.model;
                root.typeIntoApp = s.typeIntoApp !== false;
            } catch (e) {}
        }
    }
}
