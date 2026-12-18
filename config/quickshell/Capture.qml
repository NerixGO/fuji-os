pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Screenshots and screen recordings (scripts/capture.sh), with the options from the capture panel
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/quickshell/scripts/capture.sh"

    property int delay: 0          // seconds before a screenshot
    property bool annotate: false  // open the editor after a screenshot
    property string recMode: "screen"
    property string recAudio: "both" // none / mic / system / both
    property int recSeconds: 0
    property var recent: []        // latest captures (paths)

    // Recording until you press stop; "saving" while the file is being finished after that
    property bool stopping: false
    property bool paused: false   // recording paused (right-click the camera, or the panel's Pause)
    readonly property bool recording: recorder.running && !stopping
    readonly property bool saving: recorder.running && stopping

    function shot(mode) {
        ShellState.openPanel = "";
        pendingShot = mode;
        shotDelay.restart(); // let the panel close before capturing
    }

    property string pendingShot: ""

    // Right-click on the bar's camera: no delay, no editor
    function quickShot(mode) {
        ShellState.openPanel = "";
        shotter.command = ["bash", root.script, "shot", mode, "0", ""];
        shotter.running = true;
    }

    // The small "saved" toast (CaptureToast.qml)
    property string toastFile: ""
    property string toastKind: "image"
    property int toastStamp: 0
    function act(what, file) {
        Quickshell.execDetached(["bash", root.script, "act", what, file]);
    }

    // Colour picker: the hex code goes to the clipboard
    property string lastColor: ""
    function pickColor() {
        ShellState.openPanel = "";
        pickDelay.restart();
    }
    Timer {
        id: pickDelay
        interval: 250
        onTriggered: picker.running = true
    }
    Process {
        id: picker
        command: ["bash", root.script, "pick"]
        stdout: StdioCollector {
            onStreamFinished: {
                const hex = this.text.trim();
                if (/^#[0-9a-fA-F]{6}$/.test(hex))
                    root.lastColor = hex;
            }
        }
    }

    Timer {
        id: shotDelay
        interval: 250
        onTriggered: {
            shotter.command = ["bash", root.script, "shot", root.pendingShot, String(root.delay), root.annotate ? "edit" : ""];
            shotter.running = true;
        }
    }

    // Pause / resume: the script ends the current segment and starts a new one on resume
    function togglePause() {
        if (!recording)
            return;
        recorder.signal(10); // SIGUSR1
        paused = !paused;
    }

    function toggleRecording() {
        if (recording) {
            stopping = true;      // the bar stops showing "recording" right away
            recorder.signal(15);  // SIGTERM: the script finishes and saves the file
        } else if (!saving) {
            startRecording();
        }
    }

    function startRecording() {
        ShellState.openPanel = "";
        recSeconds = 0;
        recStart.restart();
    }

    Timer {
        id: recStart
        interval: 250
        onTriggered: {
            root.paused = false;
            recorder.command = ["bash", root.script, "record", root.recMode, root.recAudio];
            recorder.running = true;
        }
    }

    function save() {
        settingsFile.setText(JSON.stringify({ delay: delay, annotate: annotate, recMode: recMode, recAudio: recAudio }) + "\n");
    }

    function refreshRecent() {
        recentProc.running = true;
    }

    Process {
        id: shotter
        onExited: root.refreshRecent()
    }

    Process {
        id: recorder
        onExited: {
            root.stopping = false;
            root.paused = false;
            root.refreshRecent();
        }
    }

    Timer {
        running: root.recording && !root.paused
        repeat: true
        interval: 1000
        onTriggered: root.recSeconds += 1
    }

    Process {
        id: recentProc
        command: ["sh", "-c", `ls -t "$(xdg-user-dir PICTURES)"/Screenshots/*.png "$(xdg-user-dir VIDEOS)"/Recordings/*.mp4 2>/dev/null | head -4`]
        stdout: StdioCollector {
            onStreamFinished: root.recent = this.text.trim().split("\n").filter(s => s !== "")
        }
    }

    FileView {
        id: settingsFile
        path: Quickshell.env("HOME") + "/.config/quickshell/capture.json"
        onLoaded: {
            try {
                const s = JSON.parse(text());
                root.delay = s.delay || 0;
                root.annotate = s.annotate === true;
                root.recMode = s.recMode || root.recMode;
                root.recAudio = s.recAudio || root.recAudio;
            } catch (e) {}
        }
    }

    // `qs ipc call capture record` (start / stop) / `recording`
    IpcHandler {
        target: "capture"
        function record(): void {
            root.toggleRecording();
        }
        function recording(): bool {
            return root.recording;
        }
        function pause(): void {
            root.togglePause();
        }
        // `qs ipc call capture shot area` (area / window / screen / all): same as the capture panel
        function shot(mode: string): void {
            root.shot(mode);
        }
        // capture.sh: a capture was saved → the small toast (kind: image / video)
        function toast(kind: string, file: string): void {
            root.toastKind = kind;
            root.toastFile = file;
            root.toastStamp += 1;
            root.refreshRecent();
        }
        // `qs ipc call capture pick`: colour picker
        function pick(): void {
            root.pickColor();
        }
    }

    GlobalShortcut {
        name: "record"
        description: "Start / stop screen recording"
        onPressed: root.toggleRecording()
    }

    GlobalShortcut {
        name: "dictate"
        description: "Start / stop dictation"
        onPressed: Dictation.toggle()
    }

    Component.onCompleted: refreshRecent()
}
