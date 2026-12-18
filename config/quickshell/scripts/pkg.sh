#!/usr/bin/env bash
# App store / uninstall helper for the Quickshell app menu.
#
#   pkg.sh which <desktop-id>          JSON: how the app was installed and whether it can be removed
#   pkg.sh refresh                     rebuild ~/.cache/quickshell/store.tsv (Fedora repos + Flathub)
#   pkg.sh install <dnf|flatpak> <id>  install in a terminal (you see and confirm what happens)
#   pkg.sh remove <dnf|flatpak|snap|steam> <id>
#
# Installs/removals always run in a visible terminal so dnf/flatpak can show the full transaction
# and ask for confirmation (and sudo) there.
set -u
cache="$HOME/.cache/quickshell/store.tsv"

# Packages that keep the desktop, login or package manager working: never offered for removal
protected='^(kernel.*|systemd.*|glibc.*|bash|coreutils|dnf.*|rpm.*|sudo|polkit.*|dbus.*|pipewire.*|wireplumber|NetworkManager.*|mesa.*|xorg-x11.*|plasma.*|kwin.*|sddm.*|gnome-shell|mutter|hypr.*|quickshell|kitty|dolphin|konsole|xdg-desktop-portal.*|flatpak|snapd|fedora-.*|firewalld.*|selinux.*|shadow-utils|util-linux.*|grub2.*|shim.*|nvidia.*|akmod.*|bluez.*|upower|power-profiles-daemon|tuned.*|fprintd.*|pam.*)$'

desktop_path() {
    for d in "$HOME/.local/share/applications" /usr/local/share/applications /usr/share/applications \
        "$HOME/.local/share/flatpak/exports/share/applications" /var/lib/flatpak/exports/share/applications \
        /var/lib/snapd/desktop/applications; do
        [ -f "$d/$1.desktop" ] && { echo "$d/$1.desktop"; return; }
    done
    return 1
}

json() { # kind name removable reason
    printf '{"kind":"%s","name":"%s","removable":%s,"reason":"%s"}\n' "$1" "$2" "$3" "$4"
}

which_pkg() {
    local id="$1" path exe
    path=$(desktop_path "$id") || { json none "" false "not found"; return; }

    case "$path" in
        */flatpak/exports/*) json flatpak "$(basename "$path" .desktop)" true ""; return ;;
        /var/lib/snapd/*) json snap "$(basename "$path" .desktop | cut -d_ -f1)" true ""; return ;;
    esac

    # Steam game shortcut: steam steam://rungameid/<appid>
    if grep -q '^Exec=.*steam://rungameid/' "$path"; then
        json steam "$(grep -o 'steam://rungameid/[0-9]*' "$path" | head -1 | grep -o '[0-9]*$')" true ""
        return
    fi
    # Our own custom entry
    case "$(basename "$path")" in custom-*) json custom "$id" true ""; return ;; esac

    # System desktop file (or a personal copy of one): ask rpm who owns it
    local sys
    sys=$(ls /usr/share/applications/"$id".desktop /usr/local/share/applications/"$id".desktop 2>/dev/null | head -1)
    if [ -n "$sys" ]; then
        local name
        name=$(rpm -qf --qf '%{NAME}\n' "$sys" 2>/dev/null | head -1)
        if [ -z "$name" ] || echo "$name" | grep -q 'not owned'; then
            json none "" false "not from a package"
        elif echo "$name" | grep -qE "$protected"; then
            json dnf "$name" false "part of the system"
        else
            json dnf "$name" true ""
        fi
        return
    fi
    json none "" false "installed by hand"
}

refresh() {
    mkdir -p "$(dirname "$cache")"
    local tmp="$cache.tmp"
    {
        # Flathub apps first (desktop apps), then everything in the Fedora repos
        local installed_fp
        installed_fp=$(flatpak list --app --columns=application 2>/dev/null)
        flatpak remote-ls flathub --app --columns=application,name,description 2>/dev/null |
            while IFS=$'\t' read -r app name desc; do
                inst=0
                grep -qxF "$app" <<<"$installed_fp" && inst=1
                printf 'flatpak\t%s\t%s\t%s\t%s\n' "$app" "$name" "$desc" "$inst"
            done
        rpm -qa --qf '%{NAME}\n' | sort -u >"$tmp.installed"
        dnf repoquery --quiet --latest-limit 1 --arch x86_64,noarch --qf '%{name}\t%{summary}\n' 2>/dev/null |
            sort -u -t$'\t' -k1,1 |
            awk -F'\t' -v inst="$tmp.installed" 'BEGIN { while ((getline l < inst) > 0) have[l] = 1 }
                { printf "dnf\t%s\t%s\t%s\t%d\n", $1, $1, $2, ($1 in have) }'
    } >"$tmp"
    rm -f "$tmp.installed"
    mv "$tmp" "$cache"
    wc -l <"$cache"
}

in_terminal() { # title, command
    kitty --title "$1" sh -c "$2; echo; read -rp 'Done. Press Enter to close… ' _" &
}

case "${1:-}" in
    which) which_pkg "$2" ;;
    refresh) refresh ;;
    install)
        case "$2" in
            dnf) in_terminal "Install $3" "sudo dnf install '$3'" ;;
            flatpak) in_terminal "Install $3" "flatpak install flathub '$3'" ;;
        esac
        ;;
    remove)
        case "$2" in
            dnf) echo "$3" | grep -qE "$protected" && exit 1; in_terminal "Remove $3" "sudo dnf remove '$3'" ;;
            flatpak) in_terminal "Remove $3" "flatpak uninstall '$3'" ;;
            snap) in_terminal "Remove $3" "sudo snap remove '$3'" ;;
            steam) steam "steam://uninstall/$3" >/dev/null 2>&1 & ;;
        esac
        ;;
    *) echo "usage: pkg.sh which|refresh|install|remove ..." >&2; exit 2 ;;
esac
