# Fuji OS

My Hyprland + FujiShell (Quickshell) desktop for Fedora. It installs alongside KDE/GNOME and shows up as its own session on the login screen.

## Install on a new machine

```sh
git clone git@github.com:<you>/fuji-os.git
cd fuji-os
./install.sh
```

Then log out and choose **Hyprland · Fuji OS** on the login screen.

What the installer does:
- enables the `nett00n/hyprland` COPR and installs Hyprland, Quickshell, hyprlock/hypridle and the tools the shell calls
- copies `config/` → `~/.config` and `local/` → `~/.local` (anything it replaces is backed up to `~/.config/fuji-backup-<date>/`)
- builds the patched hyprbars plugin (`hyprbars/`) → `~/.local/lib/hyprland/libhyprbars-fuji.so`
- installs `/usr/local/bin/fuji-session` and the login-screen entry (`config/fuji/system/install-login.sh`)

Options: `SKIP_PACKAGES=1 ./install.sh` (configs only), `SKIP_HYPRBARS=1`.

## Layout

| Path | What |
|---|---|
| `config/hypr/` | `hyprland.lua` (Lua config), `fuji.lua` (theme values), hyprlock, hypridle |
| `config/quickshell/` | FujiShell: bar, panels, launcher, Spotlight, Alt+Tab, music, Fuji Settings (Super+I) |
| `config/fuji/` | settings.json, assets, session/lock/helper scripts, hyprbars patch |
| `config/fastfetch/` | fastfetch branding (`ff`) |
| `config/systemd/user/` | fuji-session.target, calendar sync timer |
| `hyprbars/` | hyprbars source (hyprland-plugins 2e03a09, for Hyprland 0.57.2) with the Fuji patch applied |

## After installing

- Per-machine things are left out on purpose: monitor layout (`~/.config/hypr/monitors.conf`, `screen_layout`), wallpaper, weather location, Google Calendar OAuth client. Set them in Fuji Settings.
- Google Calendar: put an OAuth client file at `~/.config/quickshell/gcal/client_secret.json`, then use Connect in the calendar panel. CalDAV via vdirsyncer: configure it, then `systemctl --user enable --now fuji-calsync.timer`.
- If hyprbars fails to build after a Hyprland update, rerun `./install.sh` with `SKIP_PACKAGES=1`.
