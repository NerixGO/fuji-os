//@ pragma IconTheme Papirus-Dark
//@ pragma UseQApplication

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

ShellRoot {
    // Wallpaper (one per screen) with the right-click desktop menu
    Variants {
        model: Quickshell.screens
        delegate: Background {}
    }

    WallpaperPicker {}

    // Right-click menu for the desktop and empty bar space (one per screen)
    Variants {
        model: Quickshell.screens
        delegate: ContextMenu {}
    }

    Launcher {
        id: appLauncher
    }

    Variants {
        model: Quickshell.screens

        delegate: Bar {
            launcher: appLauncher
        }
    }

    AltTab {}

    Spotlight {}

    NotificationPopups {}
    PolkitDialog {} // password prompts for admin actions, in Fuji's style

    DictationOverlay {}

    ChatWindow {}
    SystemMonitor {}
    SettingsApp {}
    FullscreenExit {}
    ModeOsd {} // floating / tiling, max / normal: a small pill instead of Hyprland's notice
    CaptureToast {} // "Screenshot copied": thumbnail, Edit / Folder
    LyricsOsd {} // the song's lyrics as subtitles (media panel → Lyrics → On screen)

    // Open a bar panel from outside, e.g. `qs ipc call panel toggle sound`
    // (sound, network, bluetooth, battery, keyboard, calendar, power)
    IpcHandler {
        target: "panel"
        function toggle(name: string): void {
            ShellState.togglePanel(name);
        }
        function current(): string {
            return ShellState.openPanel;
        }
        // Right-click menu at a point on the focused screen (`qs ipc call panel menu 900 300`)
        function closeMenu(): void {
            ShellState.menuScreen = "";
        }
        function menu(x: int, y: int): void {
            ShellState.showMenu(Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "", x, y);
        }
    }

    // Floating mode state pushed from hyprland.lua (Super+Shift+T)
    IpcHandler {
        target: "modes"
        function setFloat(on: bool): void {
            ShellState.floatMode = on;
        }
        function setMax(on: bool): void {
            ShellState.maxMode = on;
        }
    }
}
