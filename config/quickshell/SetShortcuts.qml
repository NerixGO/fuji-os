import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Fuji Settings → Shortcuts: change, turn off or reset any shortcut, and add your own.
// Changes go to Settings.shortcuts (overrides by name, custom list) → fuji.lua → Hyprland reload.
ColumnLayout {
    id: page
    spacing: 16

    property var binds: []      // from hyprctl (described ones)
    property string filter: ""
    property string editing: "" // name of the shortcut being changed

    function refresh() {
        bindsProc.running = true;
    }
    Component.onCompleted: refresh()
    Connections {
        target: Settings.shortcuts
        function onOverridesChanged() { refreshLater.restart(); }
        function onCustomChanged() { refreshLater.restart(); }
    }
    Timer { id: refreshLater; interval: 900; onTriggered: page.refresh() } // after Hyprland reloaded

    Process {
        id: bindsProc
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.binds = JSON.parse(this.text).filter(b => b.has_description);
                } catch (e) {}
            }
        }
    }

    // "SUPER + SHIFT + K" from a hyprctl bind
    function keysOf(b) {
        const mods = [];
        if (b.modmask & 64) mods.push("SUPER");
        if (b.modmask & 4) mods.push("CTRL");
        if (b.modmask & 8) mods.push("ALT");
        if (b.modmask & 1) mods.push("SHIFT");
        return mods.concat([b.key]).join(" + ");
    }
    // Pretty key caps for "SUPER + SHIFT + K"
    function caps(keys) {
        const names = { "mouse:272": "Left drag", "mouse:273": "Right drag", RETURN: "Enter", SPACE: "Space", ESCAPE: "Esc", BACKSPACE: "Backspace", TAB: "Tab",
            PRINT: "PrtSc", SUPER: "Super", CTRL: "Ctrl", ALT: "Alt", SHIFT: "Shift", XF86AUDIORAISEVOLUME: "Vol +", XF86AUDIOLOWERVOLUME: "Vol −",
            XF86AUDIOMUTE: "Mute", XF86AUDIOMICMUTE: "Mic mute", XF86MONBRIGHTNESSUP: "Bright +", XF86MONBRIGHTNESSDOWN: "Bright −",
            XF86AUDIONEXT: "Next", XF86AUDIOPREV: "Prev", XF86AUDIOPLAY: "Play", XF86AUDIOPAUSE: "Pause" };
        return keys.split("+").map(k => k.trim()).filter(k => k).map(k => names[k.toUpperCase()] || (k.length === 1 ? k.toUpperCase() : k));
    }
    // Which shortcut already uses these keys (other than `except`)
    function conflict(keys, except) {
        const norm = k => k.toUpperCase().split("+").map(s => s.trim()).sort().join("+");
        const hit = binds.find(b => b.description !== except && norm(keysOf(b)) === norm(keys));
        return hit ? hit.description : "";
    }

    readonly property var overrides: Settings.shortcuts.overrides || ({})
    readonly property var customNames: (Settings.shortcuts.custom || []).map(c => c.name || c.command)
    // Built-in shortcuts: live ones plus ones turned off (not in hyprctl anymore)
    readonly property var rows: {
        const live = binds.filter(b => !customNames.includes(b.description)).map(b => ({ name: b.description, keys: keysOf(b), off: false }));
        const off = Object.keys(overrides).filter(n => overrides[n] === "" && !live.some(r => r.name === n)).map(n => ({ name: n, keys: "", off: true }));
        const all = live.concat(off);
        return filter ? all.filter(r => (r.name + " " + r.keys).toLowerCase().includes(filter.toLowerCase())) : all;
    }

    function setOverride(name, keys) { // keys: string, "" = off, null = back to default
        const o = Object.assign({}, overrides);
        if (keys === null)
            delete o[name];
        else
            o[name] = keys;
        Settings.shortcuts.overrides = o;
        Settings.save();
        editing = "";
    }

    // ---- Key capture: press the new combination ----
    component KeyCapture: Rectangle {
        id: cap
        property string keys: ""
        signal done(string keys)
        signal cancelled
        implicitWidth: 230
        implicitHeight: 32
        radius: 9
        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
        border.width: 1
        border.color: Theme.accent
        Component.onCompleted: forceActiveFocus()
        focus: true
        Label {
            anchors.centerIn: parent
            text: cap.keys || "Press the new keys…"
            color: cap.keys ? Theme.text : Theme.subtext
            font.pixelSize: 12
        }
        Keys.onPressed: e => {
            e.accepted = true;
            if (e.key === Qt.Key_Escape && !e.modifiers) { cap.cancelled(); return; }
            const mods = [];
            if (e.modifiers & Qt.MetaModifier) mods.push("SUPER");
            if (e.modifiers & Qt.ControlModifier) mods.push("CTRL");
            if (e.modifiers & Qt.AltModifier) mods.push("ALT");
            if (e.modifiers & Qt.ShiftModifier) mods.push("SHIFT");
            const special = { [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "Return", [Qt.Key_Space]: "SPACE", [Qt.Key_Tab]: "TAB", [Qt.Key_Backtab]: "TAB",
                [Qt.Key_Escape]: "ESCAPE", [Qt.Key_Backspace]: "BACKSPACE", [Qt.Key_Delete]: "DELETE", [Qt.Key_Home]: "HOME", [Qt.Key_End]: "END",
                [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down", [Qt.Key_Print]: "Print",
                [Qt.Key_PageUp]: "Prior", [Qt.Key_PageDown]: "Next", [Qt.Key_Insert]: "INSERT" };
            let key = special[e.key];
            if (!key && e.key >= Qt.Key_F1 && e.key <= Qt.Key_F24) key = "F" + (e.key - Qt.Key_F1 + 1);
            if (!key && e.key >= Qt.Key_A && e.key <= Qt.Key_Z) key = String.fromCharCode(e.key);
            if (!key && e.key >= Qt.Key_0 && e.key <= Qt.Key_9) key = String.fromCharCode(e.key);
            if (!key && [Qt.Key_Minus, Qt.Key_Equal, Qt.Key_Comma, Qt.Key_Period, Qt.Key_Slash, Qt.Key_Semicolon, Qt.Key_Apostrophe, Qt.Key_BracketLeft, Qt.Key_BracketRight, Qt.Key_Backslash, Qt.Key_QuoteLeft].includes(e.key))
                key = ({ [Qt.Key_Minus]: "minus", [Qt.Key_Equal]: "equal", [Qt.Key_Comma]: "comma", [Qt.Key_Period]: "period", [Qt.Key_Slash]: "slash", [Qt.Key_Semicolon]: "semicolon",
                    [Qt.Key_Apostrophe]: "apostrophe", [Qt.Key_BracketLeft]: "bracketleft", [Qt.Key_BracketRight]: "bracketright", [Qt.Key_Backslash]: "backslash", [Qt.Key_QuoteLeft]: "grave" })[e.key];
            if (!key) { cap.keys = mods.join(" + ") + (mods.length ? " + …" : ""); return; } // only modifiers so far
            cap.keys = mods.concat([key]).join(" + ");
            cap.done(cap.keys);
        }
    }

    component KeyCaps: Row {
        property string keys: ""
        spacing: 5
        Repeater {
            model: page.caps(parent.keys)
            Rectangle {
                required property string modelData
                width: keyLabel.implicitWidth + 16
                height: 24
                radius: 6
                color: "#14ffffff"
                border.width: 1
                border.color: Theme.border
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1 } height: 2; radius: 1; color: "#18000000" }
                Label { id: keyLabel; anchors.centerIn: parent; text: modelData; font.pixelSize: 11; font.weight: Font.DemiBold }
            }
        }
    }

    STextBox {
        Layout.fillWidth: true
        implicitHeight: 36
        placeholder: "Filter shortcuts…"
        onTextChanged: page.filter = text
    }

    // ---- Your own ----
    SSection {
        title: "Your shortcuts"
        hint: "run any command or app with the keys you choose"
        resetGroup: "shortcuts"
        resetKeys: ["custom"]

        Repeater {
            model: Settings.shortcuts.custom || []
            SRow {
                id: own
                required property var modelData
                required property int index
                divider: index > 0
                icon: "bolt"
                title: modelData.name || modelData.command
                subtitle: modelData.command
                KeyCaps { keys: own.modelData.keys }
                SButton {
                    danger: true
                    icon: "delete"
                    onClicked: {
                        const c = (Settings.shortcuts.custom || []).slice();
                        c.splice(own.index, 1);
                        Settings.shortcuts.custom = c;
                        Settings.save();
                    }
                }
            }
        }

        // Add form
        ColumnLayout {
            id: addForm
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 8
            property string keys: ""
            property bool capturing: false
            readonly property string clash: keys ? page.conflict(keys, "") : ""
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                STextBox { id: newName; implicitWidth: 170; placeholder: "Name (e.g. Open Spotify)" }
                STextBox { id: newCommand; Layout.fillWidth: true; mono: true; placeholder: "Command (e.g. spotify, or kitty -e btop)" }
            }
            RowLayout {
                spacing: 8
                Loader {
                    active: addForm.capturing
                    visible: active
                    sourceComponent: KeyCapture {
                        onDone: k => { addForm.keys = k; addForm.capturing = false; }
                        onCancelled: addForm.capturing = false
                    }
                }
                SButton {
                    visible: !addForm.capturing
                    icon: "keyboard"
                    text: addForm.keys ? "Keys: " + page.caps(addForm.keys).join(" + ") : "Choose keys"
                    onClicked: addForm.capturing = true
                }
                Label { visible: addForm.clash !== ""; text: "Already used by “" + addForm.clash + "”"; color: Theme.yellow; font.pixelSize: 11 }
                Item { Layout.fillWidth: true }
                SButton {
                    primary: true
                    icon: "add"
                    text: "Add shortcut"
                    onClicked: {
                        if (!addForm.keys || !newCommand.text.trim())
                            return;
                        const c = (Settings.shortcuts.custom || []).slice();
                        c.push({ keys: addForm.keys, command: newCommand.text.trim(), name: newName.text.trim() });
                        Settings.shortcuts.custom = c;
                        Settings.save();
                        addForm.keys = "";
                        newName.text = "";
                        newCommand.text = "";
                    }
                }
            }
        }
    }

    // ---- Built-in ----
    SSection {
        title: "Fuji shortcuts"
        hint: "click the keys to change them"
        resetGroup: "shortcuts"
        resetKeys: ["overrides"]

        Repeater {
            model: page.rows
            SRow {
                id: row
                required property var modelData
                required property int index
                readonly property bool changed: page.overrides[modelData.name] !== undefined
                readonly property bool isEditing: page.editing === modelData.name
                divider: index > 0
                implicitHeight: 46
                title: modelData.name
                subtitle: modelData.off ? "Turned off" : changed ? "Changed" : ""

                Loader {
                    active: row.isEditing
                    visible: active
                    sourceComponent: KeyCapture {
                        onDone: k => {
                            const c = page.conflict(k, row.modelData.name);
                            if (c)
                                keys = k + "  — used by “" + c + "”, press others";
                            else
                                page.setOverride(row.modelData.name, k);
                        }
                        onCancelled: page.editing = ""
                    }
                }
                Rectangle {
                    visible: !row.isEditing
                    implicitWidth: capsRow.implicitWidth + 12
                    implicitHeight: 30
                    radius: 8
                    color: capsMouse.containsMouse ? Theme.hover : "transparent"
                    KeyCaps { id: capsRow; anchors.centerIn: parent; keys: row.modelData.keys; opacity: row.modelData.off ? 0.4 : 1 }
                    Label { visible: row.modelData.off; anchors.centerIn: parent; text: "off"; color: Theme.subtext; font.pixelSize: 11 }
                    MouseArea { id: capsMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: page.editing = row.modelData.name }
                }
                SButton {
                    visible: !row.modelData.off && !row.isEditing
                    icon: "block"
                    onClicked: page.setOverride(row.modelData.name, "")
                }
                SButton {
                    visible: row.changed && !row.isEditing
                    icon: "restart_alt"
                    onClicked: page.setOverride(row.modelData.name, null)
                }
            }
        }
    }

    Label {
        Layout.leftMargin: 4
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: "Keys already taken by another Fuji shortcut can't reach this window while you press them — turn that one off first. Esc cancels."
        font.pixelSize: 11
        color: Theme.subtext
    }
}
