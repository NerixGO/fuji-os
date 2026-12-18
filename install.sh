#!/usr/bin/env bash
# Fuji OS installer: Hyprland (Lua config) + FujiShell (Quickshell) on Fedora.
# Run as your normal user from the repo folder:  ./install.sh
# It asks for sudo for packages and the login-screen session. Your KDE/GNOME stays intact.
# Existing files it replaces are backed up to ~/.config/fuji-backup-<date>/.
set -euo pipefail

REPO=$(cd "$(dirname "$0")" && pwd)
STAMP=$(date +%Y%m%d-%H%M%S)
BACKUP="$HOME/.config/fuji-backup-$STAMP"

say() { printf '\n\033[1;35m==>\033[0m %s\n' "$*"; }

[ "$(id -u)" -ne 0 ] || { echo "Run as your normal user, not root."; exit 1; }
grep -qi fedora /etc/os-release || echo "Warning: this was built for Fedora; continuing anyway."

# ---------------------------------------------------------------- packages
if [ "${SKIP_PACKAGES:-0}" != 1 ]; then
    say "Installing packages (sudo)"
    sudo dnf install -y dnf-plugins-core
    sudo dnf copr enable -y nett00n/hyprland
    sudo dnf install -y \
        hyprland hyprland-devel hyprlock hypridle hyprpicker quickshell \
        xdg-desktop-portal-hyprland \
        kitty fastfetch grim slurp satty wl-clipboard wf-recorder wtype ydotool \
        mpv yt-dlp ImageMagick ddcutil jq socat libnotify pipewire-utils \
        NetworkManager python3 python3-gobject vdirsyncer zip \
        cmake gcc-c++ pkgconf-pkg-config git rsync
    # ffmpeg: full build from RPM Fusion if enabled, otherwise Fedora's ffmpeg-free
    sudo dnf install -y ffmpeg 2>/dev/null || sudo dnf install -y ffmpeg-free
    # optional, used if present: brightnessctl playerctl
    sudo dnf install -y brightnessctl playerctl 2>/dev/null || true
fi

# ---------------------------------------------------------------- config files
say "Copying config (backup of anything replaced: $BACKUP)"
copy_tree() {   # copy_tree <src dir> <dest dir>
    local src=$1 dst=$2
    (cd "$src" && find . -type f) | while read -r f; do
        f=${f#./}
        if [ -e "$dst/$f" ]; then
            mkdir -p "$BACKUP/$(dirname "${dst#$HOME/}/$f")"
            cp -a "$dst/$f" "$BACKUP/${dst#$HOME/}/$f"
        fi
        mkdir -p "$dst/$(dirname "$f")"
        cp -a "$src/$f" "$dst/$f"
        # paths were written for the original user's home
        if grep -Iq /home/devax "$dst/$f" 2>/dev/null; then
            sed -i "s|/home/devax|$HOME|g" "$dst/$f"
        fi
    done
}
copy_tree "$REPO/config" "$HOME/.config"
copy_tree "$REPO/local"  "$HOME/.local"

mkdir -p "$HOME/.local/bin"
ln -sf "$HOME/.config/fuji/system/fuji-float" "$HOME/.local/bin/fuji-float"
ln -sf "$HOME/.config/fuji/system/fuji-lock"  "$HOME/.local/bin/fuji-lock"
chmod +x "$HOME"/.config/fuji/system/* "$HOME"/.config/hypr/scripts/* \
         "$HOME"/.config/quickshell/scripts/* "$HOME"/.config/fastfetch/*.sh "$HOME"/.config/fastfetch/*.py 2>/dev/null || true

# ---------------------------------------------------------------- hyprbars (Fuji build)
if [ "${SKIP_HYPRBARS:-0}" != 1 ]; then
    say "Building the Fuji hyprbars plugin"
    build=$(mktemp -d)
    cp -a "$REPO/hyprbars/." "$build/"
    if cmake -S "$build" -B "$build/build" -DCMAKE_BUILD_TYPE=Release >/dev/null \
       && cmake --build "$build/build" -j"$(nproc)"; then
        mkdir -p "$HOME/.local/lib/hyprland"
        cp "$build/build/libhyprbars.so" "$HOME/.local/lib/hyprland/libhyprbars-fuji.so"
        # hyprland.lua only loads the plugin on the Hyprland version it was built for
        Hyprland --version | head -1 | awk '{print $2}' > "$HOME/.local/lib/hyprland/libhyprbars-fuji.version"
        echo "installed ~/.local/lib/hyprland/libhyprbars-fuji.so"
    else
        echo "hyprbars build failed (Hyprland version mismatch?). Fuji still runs, just without title bars."
    fi
    rm -rf "$build"
fi

# ---------------------------------------------------------------- user services
systemctl --user daemon-reload || true
# Calendar sync: enable after you've set up vdirsyncer (~/.config/vdirsyncer/config):
#   systemctl --user enable --now fuji-calsync.timer

# ---------------------------------------------------------------- login session
say "Adding 'Hyprland · Fuji OS' to the login screen (sudo)"
sudo sh "$HOME/.config/fuji/system/install-login.sh"

say "Done. Log out and pick 'Hyprland · Fuji OS' on the login screen."
echo "Super+I opens Fuji Settings (wallpaper, weather, displays, keyboard...)."
