#!/usr/bin/env python3
"""Theme-colored assets for places outside the shell (lock screen): run after a theme change.

Writes
  ~/.config/fuji/assets/fuji-logo.png   the Fuji badge (mountain + sun on the accent gradient)
  ~/.config/hypr/fuji-colors.conf        $fuji_* color variables for hyprlock (source = …)
  ~/.config/fastfetch/*                   fastfetch configs + Mount Fuji logo in the theme colors (brand.py)
Colors come from ~/.config/fuji/settings.json (theme.accent / theme.accent2).
"""
import json
import os

from PIL import Image, ImageDraw

HOME = os.path.expanduser("~")
try:
    theme = json.load(open(f"{HOME}/.config/fuji/settings.json"))["theme"]
except Exception:
    theme = {"accent": "#33ccff", "accent2": "#00ff99"}


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


a1, a2 = rgb(theme.get("accent", "#33ccff")), rgb(theme.get("accent2", "#00ff99"))

# ---- Logo badge (the shared Fuji mark, same as FujiLogo.qml) ----
import sys
sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import fuji_mark  # noqa: E402

os.makedirs(f"{HOME}/.config/fuji/assets", exist_ok=True)
fuji_mark.draw(256, a1, a2, badge=True).save(f"{HOME}/.config/fuji/assets/fuji-logo.png")

# ---- Colors for hyprlock ----
hx = lambda c, a="ff": "%02x%02x%02x%s" % (c + (a,))
with open(f"{HOME}/.config/hypr/fuji-colors.conf", "w") as f:
    f.write("# Written by Fuji (fuji-assets.py) from the theme; sourced by hyprlock.conf\n")
    f.write(f"$fuji_accent = rgba({hx(a1)})\n")
    f.write(f"$fuji_accent2 = rgba({hx(a2)})\n")
    f.write(f"$fuji_gradient = rgba({hx(a1, 'ee')}) rgba({hx(a2, 'ee')}) 45deg\n")
    f.write(f"$fuji_glow = rgba({a1[0]}, {a1[1]}, {a1[2]}, 0.22)\n")
    f.write(f"$fuji_accent_hex = {hx(a1)[:6]}\n")
# ---- kitty: terminal colors follow the theme (kitty.conf includes fuji-theme.conf) ----
def mix(a, b, t):
    return tuple(round(a[k] + (b[k] - a[k]) * t) for k in range(3))


hexc = lambda c: "#%02x%02x%02x" % c
bg = mix((22, 22, 32), a1, 0.06)
kitty = {
    "foreground": "#cdd6f4", "background": hexc(bg),
    "selection_foreground": "#cdd6f4", "selection_background": hexc(mix(bg, a1, 0.38)),
    "cursor": hexc(a1), "cursor_text_color": hexc(bg), "url_color": hexc(a2),
    "active_border_color": hexc(a1), "inactive_border_color": hexc(mix(bg, (255, 255, 255), 0.18)),
    "bell_border_color": "#e5c890",
    "active_tab_foreground": hexc(bg), "active_tab_background": hexc(a1),
    "inactive_tab_foreground": "#a6adc8", "inactive_tab_background": hexc(mix(bg, (0, 0, 0), 0.25)),
    "tab_bar_background": hexc(mix(bg, (0, 0, 0), 0.35)),
    "mark1_foreground": hexc(bg), "mark1_background": hexc(a1),
    "mark2_foreground": hexc(bg), "mark2_background": hexc(a2),
    # 16 colors: Catppuccin's red / green / yellow / magenta; blue and cyan are the theme's accents
    "color0": hexc(mix(bg, (255, 255, 255), 0.22)), "color8": hexc(mix(bg, (255, 255, 255), 0.32)),
    "color1": "#e78284", "color9": "#ea999c",
    "color2": "#a6d189", "color10": "#b5dca0",
    "color3": "#e5c890", "color11": "#ecd6a8",
    "color4": hexc(a1), "color12": hexc(mix(a1, (255, 255, 255), 0.25)),
    "color5": "#f4b8e4", "color13": "#f7c9eb",
    "color6": hexc(a2), "color14": hexc(mix(a2, (255, 255, 255), 0.25)),
    "color7": "#b5bfe2", "color15": "#d6dcf4",
}
with open(f"{HOME}/.config/kitty/fuji-theme.conf", "w") as f:
    f.write("# Written by Fuji (fuji-assets.py) from the theme; kitty.conf includes it. Edit the theme, not this.\n")
    for k, v in kitty.items():
        f.write(f"{k:<24} {v}\n")
subprocess_kitty = __import__("subprocess")
subprocess_kitty.run(["pkill", "-USR1", "-x", "kitty"], stdout=subprocess_kitty.DEVNULL, stderr=subprocess_kitty.DEVNULL)  # live reload

# ---- fastfetch: logo and colors follow the theme too ----
import subprocess  # noqa: E402
subprocess.run(["python3", f"{HOME}/.config/fastfetch/brand.py"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
print("ok")

# ---- Qt apps in the Fuji session (qt6ct; KDE doesn't use it): a palette in the theme's colors ----
# Their dialogs (errors, "app not responding", file pickers…) look like Fuji instead of plain Breeze
def argb(c):
    return "#ff%02x%02x%02x" % c


white, text, sub = (255, 255, 255), (205, 214, 244), (127, 132, 156)
win = mix((24, 24, 34), a1, 0.05)
base = mix((18, 18, 26), a1, 0.04)
button = mix(win, white, 0.07)
roles = [  # QPalette roles 0..21
    text, button, mix(button, white, 0.25), mix(button, white, 0.12), mix(win, (0, 0, 0), 0.4), mix(win, white, 0.05),
    text, white, text, base, win, (0, 0, 0), a1, mix(bg, (0, 0, 0), 0.3), a2, mix(a2, (128, 128, 160), 0.4),
    mix(base, white, 0.03), (0, 0, 0), mix(win, white, 0.06), text, sub, a1,
]
disabled = [mix(c, win, 0.55) if i in (0, 6, 8, 12, 14, 20) else c for i, c in enumerate(roles)]
os.makedirs(f"{HOME}/.config/qt6ct/colors", exist_ok=True)
with open(f"{HOME}/.config/qt6ct/colors/Fuji.conf", "w") as f:
    f.write("[ColorScheme]\n")
    f.write("active_colors=" + ", ".join(argb(c) for c in roles) + "\n")
    f.write("disabled_colors=" + ", ".join(argb(c) for c in disabled) + "\n")
    f.write("inactive_colors=" + ", ".join(argb(c) for c in roles) + "\n")
qt_conf = f"{HOME}/.config/qt6ct/qt6ct.conf"
try:
    lines = open(qt_conf).read().split("\n")
    lines = [f"color_scheme_path={HOME}/.config/qt6ct/colors/Fuji.conf" if l.startswith("color_scheme_path=") else
             "custom_palette=true" if l.startswith("custom_palette=") else l for l in lines]
    open(qt_conf, "w").write("\n".join(lines))
except OSError:
    pass

# ---- GTK apps in the Fuji session (GTK_THEME=Fuji-Dark): Breeze Dark in the theme's colors ----
gtk_colors = f"""
@define-color theme_selected_bg_color {hexc(a1)};
@define-color theme_selected_fg_color {hexc(mix(bg, (0, 0, 0), 0.3))};
@define-color theme_bg_color {hexc(win)};
@define-color theme_base_color {hexc(base)};
@define-color theme_fg_color {hexc(text)};
@define-color theme_text_color {hexc(text)};
@define-color theme_button_background_normal {hexc(button)};
@define-color theme_unfocused_bg_color {hexc(win)};
@define-color theme_unfocused_base_color {hexc(base)};
@define-color theme_unfocused_selected_bg_color {hexc(mix(a1, win, 0.3))};
@define-color theme_titlebar_background {hexc(win)};
@define-color theme_titlebar_background_light {hexc(mix(win, white, 0.05))};
@define-color borders {hexc(mix(win, white, 0.12))};
@define-color link_color {hexc(a2)};
@define-color accent_bg_color {hexc(a1)};
@define-color accent_color {hexc(a1)};
@define-color window_bg_color {hexc(win)};
@define-color view_bg_color {hexc(base)};
@define-color headerbar_bg_color {hexc(win)};
@define-color dialog_bg_color {hexc(win)};
@define-color popover_bg_color {hexc(mix(win, white, 0.04))};
@define-color card_bg_color {hexc(mix(win, white, 0.04))};
"""
for ver in ("gtk-3.0", "gtk-4.0"):
    d = f"{HOME}/.themes/Fuji-Dark/{ver}"
    os.makedirs(d, exist_ok=True)
    with open(f"{d}/gtk.css", "w") as f:
        f.write(f"/* Written by Fuji (fuji-assets.py): Breeze Dark in the Fuji theme's colors */\n")
        f.write(f'@import url("file:///usr/share/themes/Breeze-Dark/{ver}/gtk.css");\n' + gtk_colors)
with open(f"{HOME}/.themes/Fuji-Dark/index.theme", "w") as f:
    f.write("[Desktop Entry]\nType=X-GNOME-Metatheme\nName=Fuji-Dark\n\n[X-GNOME-Metatheme]\nGtkTheme=Fuji-Dark\n")
