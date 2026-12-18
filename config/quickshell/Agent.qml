pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// AI agent shared by the agent panel and Spotlight: pick Claude (via the Claude Code CLI and your
// plan) or a local Ollama model, see plan usage and today's activity, and hold one conversation.
Singleton {
    id: root

    readonly property var claudeAgents: [
        { id: "claude:opus", kind: "claude", model: "opus", label: "Claude Opus", note: "Most capable" },
        { id: "claude:sonnet", kind: "claude", model: "sonnet", label: "Claude Sonnet", note: "Fast and smart" },
        { id: "claude:haiku", kind: "claude", model: "haiku", label: "Claude Haiku", note: "Fastest" }
    ]
    property var ollamaAgents: []
    readonly property var agents: claudeAgents.concat(ollamaAgents)
    property string selectedId: "claude:opus"
    readonly property var selected: agents.find(a => a.id === selectedId) || claudeAgents[0]

    // Claude plan limits (from the CLI's rate-limit events) and today's Claude Code activity
    property var fiveHour: null // { used: 0..1, resetsAt: Date }
    property var weekly: null
    property var usageTime: null
    property var today: null    // { messages, sessions, outputTokens, inputTokens }
    property bool checkingUsage: false

    // Conversation
    property string question: ""
    property string answer: ""
    property bool busy: false
    property string status: ""
    property var history: []    // [{ q, a }]

    function select(id) {
        selectedId = id;
        settingsFile.setText(JSON.stringify({ agent: id }) + "\n");
    }

    function resetsIn(date) {
        const mins = Math.max(0, Math.round((date.getTime() - Date.now()) / 60000));
        if (mins < 60)
            return mins + " min";
        const h = Math.floor(mins / 60);
        return h < 48 ? h + " h " + (mins % 60) + " min" : Math.round(h / 24) + " days";
    }

    function tokens(n) {
        return n >= 1e6 ? (n / 1e6).toFixed(1) + "M" : n >= 1e3 ? Math.round(n / 1e3) + "k" : String(n);
    }

    // Stop the answer being written (keeps what arrived so far)
    function stop() {
        claude.running = false;
        if (ollamaXhr)
            ollamaXhr.abort();
        busy = false;
        status = "";
    }

    function reset() {
        claude.running = false;
        if (ollamaXhr)
            ollamaXhr.abort();
        question = "";
        answer = "";
        busy = false;
        status = "";
        history = [];
    }

    // ---- Ask the selected agent ----
    function ask(q) {
        if (q === "")
            return;
        if (answer !== "" && question !== "")
            history = history.concat([{ q: question, a: answer }]);
        question = q;
        answer = "";
        status = "Thinking…";
        busy = true;
        if (selected.kind === "ollama")
            askOllama(q);
        else
            askClaude(q);
    }

    readonly property string systemPrompt: "You are answering from a desktop quick-search box (like macOS Spotlight). " +
        "The user is on Fedora Linux with Hyprland. Answer directly and concisely; use short Markdown (lists, bold, code) when it helps."

    function askClaude(q) {
        let prompt = "";
        for (const turn of history)
            prompt += "Earlier question: " + turn.q + "\nYour earlier answer: " + turn.a + "\n\n";
        prompt += history.length > 0 ? "Follow-up question: " + q : q;

        claude.running = false;
        claude.command = ["sh", "-c", `cd "$HOME" && printf '%s' "$1" | exec claude -p --no-session-persistence \
            --model "$3" --output-format stream-json --include-partial-messages --verbose \
            --tools WebSearch WebFetch --allowedTools WebSearch WebFetch --append-system-prompt "$2"`,
            "sh", prompt, systemPrompt + " Search the web when the question needs current information.", selected.model];
        claude.running = true;
    }

    // Rate-limit info comes with every Claude reply; this also refreshes it without a real question
    function checkUsage() {
        if (checkingUsage)
            return;
        checkingUsage = true;
        probe.running = true;
        statsProc.running = true;
    }

    function readRateLimit(e) {
        const w = e.rate_limit_info && e.rate_limit_info.unifiedWindows;
        if (!w)
            return;
        if (w.five_hour)
            fiveHour = { used: w.five_hour.utilization, resetsAt: new Date(w.five_hour.resetsAt * 1000) };
        if (w.seven_day)
            weekly = { used: w.seven_day.utilization, resetsAt: new Date(w.seven_day.resetsAt * 1000) };
        usageTime = new Date();
    }

    Process {
        id: claude

        stdout: SplitParser {
            onRead: line => {
                let e;
                try {
                    e = JSON.parse(line);
                } catch (err) {
                    return;
                }
                if (e.type === "stream_event") {
                    const ev = e.event;
                    if (ev.type === "content_block_delta" && ev.delta.type === "text_delta") {
                        root.answer += ev.delta.text;
                        root.status = "";
                    } else if (ev.type === "content_block_start" && ev.content_block && ev.content_block.type.includes("tool_use")) {
                        root.status = "Searching the web…";
                    }
                } else if (e.type === "rate_limit_event") {
                    root.readRateLimit(e);
                } else if (e.type === "result") {
                    root.busy = false;
                    root.status = "";
                    if (e.is_error)
                        root.answer = root.answer || ("Claude couldn't answer: " + (e.result || e.subtype));
                    else if (root.answer === "")
                        root.answer = e.result || "";
                    statsProc.running = true;
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (root.busy && this.text.trim() !== "") {
                    root.answer = "Claude couldn't answer: " + this.text.trim();
                    root.busy = false;
                }
            }
        }
        onExited: {
            root.busy = false;
            root.status = "";
        }
    }

    // Smallest possible request (Haiku, no tools) just to read the plan limits
    Process {
        id: probe
        command: ["sh", "-c", `cd "$HOME" && printf 'Reply with one dot.' | exec claude -p --no-session-persistence --model haiku \
            --output-format stream-json --verbose --tools ""`]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const e = JSON.parse(line);
                    if (e.type === "rate_limit_event")
                        root.readRateLimit(e);
                } catch (err) {}
            }
        }
        onExited: root.checkingUsage = false
    }

    Process {
        id: statsProc
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/scripts/agentstats.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.today = JSON.parse(this.text);
                } catch (e) {}
            }
        }
    }

    // ---- Ollama (local models) ----
    property var ollamaXhr: null

    function loadOllama() {
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200)
                return;
            try {
                ollamaAgents = JSON.parse(xhr.responseText).models.map(m => ({
                    id: "ollama:" + m.name, kind: "ollama", model: m.name, label: m.name,
                    note: "Local · " + (m.size / 1e9).toFixed(1) + " GB · private, offline"
                }));
            } catch (e) {}
        };
        xhr.open("GET", "http://localhost:11434/api/tags");
        xhr.send();
    }

    function askOllama(q) {
        const messages = [{ role: "system", content: systemPrompt }];
        for (const turn of history)
            messages.push({ role: "user", content: turn.q }, { role: "assistant", content: turn.a });
        messages.push({ role: "user", content: q });

        const xhr = new XMLHttpRequest();
        let consumed = 0;
        const readNew = () => {
            const text = xhr.responseText;
            const end = text.lastIndexOf("\n");
            if (end < consumed)
                return;
            for (const line of text.slice(consumed, end).split("\n")) {
                if (line.trim() === "")
                    continue;
                try {
                    const chunk = JSON.parse(line);
                    if (chunk.message && chunk.message.content) {
                        root.answer += chunk.message.content;
                        root.status = "";
                    }
                    if (chunk.error)
                        root.answer = "Ollama: " + chunk.error;
                } catch (e) {}
            }
            consumed = end + 1;
        };
        xhr.onreadystatechange = () => {
            if (xhr.readyState === XMLHttpRequest.LOADING)
                readNew();
            else if (xhr.readyState === XMLHttpRequest.DONE) {
                readNew();
                if (xhr.status !== 200 && root.answer === "")
                    root.answer = "Couldn't reach Ollama (is it running?)";
                root.busy = false;
                root.status = "";
            }
        };
        xhr.open("POST", "http://localhost:11434/api/chat");
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send(JSON.stringify({ model: selected.model, messages: messages, stream: true }));
        ollamaXhr = xhr;
    }

    FileView {
        id: settingsFile
        path: Quickshell.env("HOME") + "/.config/quickshell/agent.json"
        onLoaded: {
            try {
                root.selectedId = JSON.parse(text()).agent || root.selectedId;
            } catch (e) {}
        }
    }

    // Keep the bar's usage up to date on its own: today's activity is read from local logs every
    // minute (free); the plan limits need a tiny Haiku request, so that runs every 5 minutes, and
    // sooner (~90 s) after you've actually been using Claude, when the number has changed.
    // Only while AI usage is on in the bar (Fuji Settings → Top bar): off = no requests at all.
    readonly property bool watching: Settings.bar.agent
    property int lastMessages: -1
    Timer {
        interval: 60000
        running: root.watching
        repeat: true
        onTriggered: statsProc.running = true
    }
    Timer {
        id: usageTimer
        interval: 5 * 60000
        running: root.watching
        repeat: true
        triggeredOnStart: true
        onTriggered: root.checkUsage()
    }
    onTodayChanged: {
        const n = today ? today.messages : -1;
        if (watching && lastMessages >= 0 && n > lastMessages && (!usageTime || new Date() - usageTime > 90000))
            checkUsage();
        lastMessages = n;
    }

    Component.onCompleted: {
        loadOllama();
        statsProc.running = true;
    }
}
