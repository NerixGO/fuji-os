#!/bin/sh
# Fuji OS: login screen setup (run as root). Re-run it if a system update brings back the
# extra session entries.
#  - installs /usr/local/bin/fuji-session + the "Hyprland · Fuji OS" session
#  - keeps only KDE Plasma, GNOME and Hyprland; the others move to wayland-sessions.hidden/
#  - pre-selects Hyprland on the login screen
set -e
here=$(dirname "$(readlink -f "$0")")
install -m 755 "$here/fuji-session" /usr/local/bin/fuji-session

cat > /usr/share/wayland-sessions/fuji.desktop <<'DESK'
[Desktop Entry]
Name=Hyprland · Fuji OS
Comment=Fuji OS: Hyprland + FujiShell
Exec=/usr/local/bin/fuji-session
Type=Application
DesktopNames=Hyprland
Keywords=tiling;wayland;compositor;fuji;
DESK

rm -f /usr/share/wayland-sessions/fuji-gaming.desktop

mkdir -p /usr/share/wayland-sessions.hidden
for s in hyprland.desktop hyprland-uwsm.desktop gnome-classic.desktop gnome-classic-wayland.desktop; do
    [ -f "/usr/share/wayland-sessions/$s" ] && mv -f "/usr/share/wayland-sessions/$s" /usr/share/wayland-sessions.hidden/
done
for s in /usr/share/xsessions/*.desktop; do
    [ -f "$s" ] || continue
    mkdir -p /usr/share/xsessions.hidden && mv -f "$s" /usr/share/xsessions.hidden/
done

conf=/etc/plasmalogin.conf
if [ ! -f "$conf" ]; then
    echo "done (no Plasma Login Manager: pick 'Hyprland · Fuji OS' on your login screen)"
    exit 0
fi
if grep -q '^PreselectedSession=' "$conf"; then
    sed -i 's/^PreselectedSession=.*/PreselectedSession=fuji.desktop/' "$conf"
else
    sed -i 's/^\[Greeter\]$/[Greeter]\nPreselectedSession=fuji.desktop/' "$conf"
fi
echo done
