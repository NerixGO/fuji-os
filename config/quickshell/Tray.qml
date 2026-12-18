import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Widgets

// System tray (Telegram, Discord, Steam, ...); left click = open app, right click = its menu
Pill {
    id: root

    visible: Settings.bar.tray && SystemTray.items.values.length > 0
    spacing: 0

    // The tray icon's window: its id / title ("TelegramDesktop", "steam", "Whatsie"…) against the
    // windows' app ids, word by word
    function windowOf(item) {
        const keys = [item.id, item.title].filter(k => k).map(k => k.toLowerCase());
        const words = keys.reduce((all, k) => all.concat(k.split(/[\s._-]+|(?=desktop)/)), [])
            .filter(w => w.length > 2 && !["status", "icon", "chrome", "tray", "app", "desktop", "notifier", "indicator"].includes(w));
        const wins = Hyprland.toplevels.values.filter(t => {
            const id = t.wayland ? t.wayland.appId.toLowerCase() : (t.lastIpcObject && t.lastIpcObject.class ? t.lastIpcObject.class.toLowerCase() : "");
            return id && (keys.some(k => k === id || id.includes(k) || k.includes(id)) || words.some(w => id.includes(w)));
        });
        return wins.length ? wins[0] : null;
    }
    // After opening an app from the tray: go to its window once it shows up
    property var waiting: null
    Timer {
        id: findNew
        interval: 250
        repeat: true
        property int tries: 0
        onRunningChanged: if (running) tries = 0
        onTriggered: {
            const w = root.waiting ? root.windowOf(root.waiting) : null;
            if (w)
                ShellState.focusWindow(w.address);
            if (w || ++tries >= 12)
                stop();
        }
    }

    Repeater {
        model: SystemTray.items

        delegate: BarButton {
            id: item

            required property var modelData

            implicitWidth: 26
            // Left click: its window is open → go to it (its workspace, focused); no window (closed
            // to the tray) → open it, then go to it. Right click (or menu-only icons): its menu.
            onClicked: mouse => {
                if (mouse.button !== Qt.LeftButton || modelData.onlyMenu) {
                    if (modelData.hasMenu)
                        menu.open();
                    return;
                }
                const w = root.windowOf(modelData);
                if (w) {
                    ShellState.focusWindow(w.address);
                } else {
                    modelData.activate();
                    root.waiting = modelData;
                    findNew.restart();
                }
            }

            IconImage {
                implicitSize: 16
                source: item.modelData.icon
            }

            QsMenuAnchor {
                id: menu
                menu: item.modelData.menu
                anchor.item: item
                anchor.rect.y: item.height + 10
            }
        }
    }
}
