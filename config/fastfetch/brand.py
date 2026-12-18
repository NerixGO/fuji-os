#!/usr/bin/env python3
"""Builds the fastfetch look for the rice: gradient block-letter wordmark + info, with two logos.

  brand.py [NAME] [TAGLINE] [random|hat|angel]      e.g. brand.py fuji "fallen from the clouds"

Writes config.jsonc (the red-hat rice bowl, logo.txt) and config-angel.jsonc (the profile picture
rendered as true-color half blocks into logo-angel.ansi). `ff` (ff.sh) picks one at random.

The name is saved in brand.json, so running it with no arguments just rebuilds.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
STATE = os.path.join(HERE, "brand.json")

brand = {"name": "fuji", "tagline": "above the clouds", "logo": "fuji"}  # defaults: Mount Fuji logo
if os.path.exists(STATE):
    brand.update(json.load(open(STATE)))
if len(sys.argv) > 1:
    brand["name"] = sys.argv[1]
# One line, at most 20 characters (longer names wrecked the layout here and in Fuji Settings)
brand["name"] = " ".join(str(brand.get("name", "")).split())[:20].strip() or "fuji"
if len(sys.argv) > 2:
    brand["tagline"] = sys.argv[2]
if len(sys.argv) > 3 and sys.argv[3] in ("random", "fuji", "hat", "angel"):
    brand["logo"] = sys.argv[3]  # which logo `ff` shows (ff.sh)
json.dump(brand, open(STATE, "w"), indent=2)

# Colors follow the Fuji theme (Fuji Settings → Appearance); re-run on every theme change
def theme_accents():
    try:
        t = json.load(open(os.path.expanduser("~/.config/fuji/settings.json")))["theme"]
        h = lambda c: tuple(int(c.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4))
        return h(t["accent"]), h(t["accent2"])
    except Exception:
        return (51, 204, 255), (0, 255, 153)


CYAN, GREEN = theme_accents()  # names kept from the default theme: first / second accent
TEAL = tuple(round((a + b) / 2) for a, b in zip(CYAN, GREEN))
DIM = "38;2;127;132;156"

# Two-row half-block font
FONT = {
    "A": ("▄▀█", "█▀█"), "B": ("█▄▄", "█▄█"), "C": ("█▀▀", "█▄▄"), "D": ("█▀▄", "█▄▀"),
    "E": ("█▀▀", "██▄"), "F": ("█▀▀", "█▀ "), "G": ("█▀▀", "█▄█"), "H": ("█ █", "█▀█"),
    "I": ("█", "█"), "J": ("  █", "█▄█"), "K": ("█▄▀", "█ █"), "L": ("█  ", "█▄▄"),
    "M": ("█▀▄▀█", "█ ▀ █"), "N": ("█▄ █", "█ ▀█"), "O": ("█▀█", "█▄█"), "P": ("█▀█", "█▀▀"),
    "Q": ("█▀█", "▀▀█"), "R": ("█▀█", "█▀▄"), "S": ("█▀", "▄█"), "T": ("▀█▀", " █ "),
    "U": ("█ █", "█▄█"), "V": ("█ █", "▀▄▀"), "W": ("█ █ █", "▀▄▀▄▀"), "X": ("▀▄▀", "█ █"),
    "Y": ("█▄█", " █ "), "Z": ("▀█", "█▄"), " ": ("  ", "  "), "-": ("   ", "▀▀▀"),
    "0": ("█▀█", "█▄█"), "1": ("▄█", " █"), "2": ("▀█", "█▄"), "3": ("▀▀█", "▄██"),
    "4": ("█ █", "▀▀█"), "5": ("█▀", "▄█"), "6": ("█▄▄", "█▄█"), "7": ("▀▀█", "  █"),
    "8": ("███", "█▄█"), "9": ("█▀█", "▀▀█"),
}


def esc(code):
    return "\u001b[" + code + "m"


def lerp(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def gradient(t):
    return lerp(CYAN, TEAL, t * 2) if t < 0.5 else lerp(TEAL, GREEN, (t - 0.5) * 2)


WORDMARK_MAX = 40  # columns the block letters may take next to the logo


def wordmark(name):
    # Too wide for the block letters: one line of bold, letter-spaced gradient text instead
    if sum(len(FONT.get(ch, FONT[" "])[0]) + 1 for ch in name.upper()) - 1 > WORDMARK_MAX:
        text = name.upper() if len(name) > 13 else " ".join(name.upper())
        width = max(len(text) - 1, 1)
        line = ""
        for i, c in enumerate(text):
            r, g, b = gradient(i / width)
            line += esc(f"1;38;2;{r};{g};{b}") + c
        return [line + esc("0")]
    rows = ["", ""]
    for ch in name.upper():
        g = FONT.get(ch, FONT[" "])
        rows[0] += g[0] + " "
        rows[1] += g[1] + " "
    width = max(len(rows[0]) - 1, 1)
    out = []
    for row in rows:
        line = ""
        for i, c in enumerate(row.rstrip()):
            r, g, b = gradient(i / width)
            line += esc(f"1;38;2;{r};{g};{b}") + c
        out.append(line + esc("0"))
    return out


def key(icon, label):
    return f"{icon}  {label}"


name = brand["name"]
Name = name[:1].upper() + name[1:]

# Nerd Font icons (codepoints checked against kitty's bundled Symbols Nerd Font)
I = {k: chr(v) for k, v in {
    "feather": 0xF06D3, "laptop": 0xF0322, "linux": 0xF17C, "clock": 0xF0150, "package": 0xF03D6,
    "window": 0xF05AF, "monitor": 0xF0379, "cpu": 0xF0EE0, "gpu": 0xF08AE, "memory": 0xF035B,
    "disk": 0xF02CA, "battery": 0xF0079,
}.items()}

D, R = esc(DIM), esc("0")  # dim secondary text / reset
TEXT = "38;2;205;214;244"
DESKTOP = ("echo \"Hyprland $(hyprctl version | awk 'NR==1{print $2}')"
           + D + " · quickshell $(qs --version 2>/dev/null | awk '{print $2}')" + R + "\"")
# Short CPU / GPU names ("Core i7-13650HX", "RTX 4060 Laptop GPU") read straight from the kernel
CPU = ("grep -m1 'model name' /proc/cpuinfo | sed -E 's/.*: //; s/[0-9]+th Gen //; s/\\((R|TM)\\)//g; s/ CPU//; s/ +/ /g'"
       " | sed \"s/$/" + D + " · $(nproc) threads" + R + "/\"")
GPU = ("m=$(grep -h Model /proc/driver/nvidia/gpus/*/information 2>/dev/null | head -1 | sed -E 's/.*NVIDIA (GeForce )?//');"
       " [ -n \"$m\" ] && echo \"$m\" || lspci | grep -m1 -iE 'vga|3d' | sed -E 's/.*\\[(.*)\\].*/\\1/'")

rows = [  # (module, icon, label) - keys get a cyan→green gradient down the list
    ({"type": "os", "format": f"{Name} {{version-id}}{D} · fedora base{R}"}, "feather", "os"),
    ({"type": "host", "format": "{version}"}, "laptop", "host"),
    ({"type": "kernel", "format": "{release}"}, "linux", "kernel"),
    ({"type": "uptime"}, "clock", "uptime"),
    ({"type": "packages", "format": f"{{rpm}} rpm{D} · {R}{{flatpak-all}} flatpak{D} · {R}{{snap}} snap"}, "package", "packages"),
    ({"type": "command", "text": DESKTOP}, "window", "desktop"),
    ({"type": "display", "format": f"{{width}}×{{height}}{D} @ {R}{{refresh-rate}} Hz"}, "monitor", "display"),
    None,
    ({"type": "command", "text": CPU}, "cpu", "cpu"),
    ({"type": "command", "text": GPU}, "gpu", "gpu"),
    ({"type": "memory", "format": f"{{percentage-bar}} {{used}}{D} / {{total}}{R}"}, "memory", "memory"),
    ({"type": "disk", "folders": "/", "format": f"{{size-percentage-bar}} {{size-used}}{D} / {{size-total}}{R}"}, "disk", "disk"),
    ({"type": "battery", "format": f"{{capacity-bar}} {{capacity}}{D} · {{status}}{R}"}, "battery", "battery"),
]

info = []
n_keys = sum(1 for r in rows if r)
i = 0
for r in rows:
    if r is None:
        info.append("break")
        continue
    mod, icon, label = r
    c = gradient(i / max(n_keys - 1, 1))
    info.append({**mod, "key": key(I[icon], label), "keyColor": "38;2;%d;%d;%d" % c})
    i += 1

modules = [
    *({"type": "custom", "format": line} for line in wordmark(name)),
    {"type": "custom", "format": f"{esc('38;2;%d;%d;%d' % CYAN)}{{$USER}}{D}@{esc('38;2;%d;%d;%d' % GREEN)}{{$HOSTNAME}}{R}  {esc('3;' + DIM)}{brand['tagline']}{R}"},
    {"type": "custom", "format": D + "─" * 42 + R},
    *info,
    "break",
    {"type": "colors", "symbol": "circle", "paddingLeft": 0},
]

config = {
    "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
    "logo": {
        "type": "file",
        "source": "~/.config/fastfetch/logo.txt",
        "color": {"1": "38;2;%d;%d;%d" % CYAN, "2": "38;2;%d;%d;%d" % TEAL, "3": "38;2;%d;%d;%d" % GREEN, "4": "38;2;240;240;250", "5": "38;2;30;30;40", "6": "38;2;30;150;200", "7": "38;2;238;0;0", "8": "38;2;150;0;10"},
        "padding": {"top": 1, "left": 1, "right": 3},
    },
    "display": {
        "separator": "  ",
        "color": {"keys": "38;2;%d;%d;%d" % tuple(round(c * 0.6 + 235 * 0.4) for c in CYAN), "output": TEXT},
        "key": {"width": 13},
        "size": {"binaryPrefix": "jedec", "ndigits": 1},
        "bar": {"char": {"elapsed": "━", "total": "━"}, "border": {"left": "", "right": ""}, "width": 8,
                "color": {"total": "38;2;69;71;90"}},
        "percent": {"type": ["bar", "num"], "color": {"green": "38;2;%d;%d;%d" % GREEN, "yellow": "38;2;249;226;175", "red": "38;2;255;95;87"}},
    },
    "modules": modules,
}


# ---- The profile picture as a logo: two pixels per character cell (▀ = top in fg, bottom in bg) ----
PICTURE = os.path.expanduser("~/.face")
PIC_COLS, PIC_ROWS = 46, 19
PIC_CROP = (30, 70, 560, 488)  # tight on the face so the eye gets enough pixels
PIC_RADIUS = 5                # rounded corners, in pixels


def picture_logo():
    from PIL import Image, ImageEnhance, ImageFilter
    img = Image.open(PICTURE).convert("RGB")
    if img.size == (682, 668):
        img = img.crop(PIC_CROP)  # the fallen angel: tight on the eye
    else:
        # Any other picture: center crop to the logo's shape so nothing gets squashed
        want = PIC_COLS / (PIC_ROWS * 2)
        w, h = img.size
        if w / h > want:
            nw = int(h * want)
            img = img.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
        else:
            nh = int(w / want)
            top = max(0, (h - nh) // 3)  # a bit above center: faces are usually in the upper part
            img = img.crop((0, top, w, top + nh))
    img = img.resize((PIC_COLS, PIC_ROWS * 2), Image.LANCZOS)
    img = img.filter(ImageFilter.UnsharpMask(radius=1, percent=60, threshold=2))
    img = ImageEnhance.Contrast(img).enhance(1.15)
    img = ImageEnhance.Color(img).enhance(1.1)
    w, h = img.size
    px = img.load()

    def inside(x, y):  # rounded-rectangle mask
        r = PIC_RADIUS
        cx = r if x < r else (w - 1 - r if x > w - 1 - r else x)
        cy = r if y < r else (h - 1 - r if y > h - 1 - r else y)
        return (x - cx) ** 2 + (y - cy) ** 2 <= r * r + r

    lines = []
    for row in range(PIC_ROWS):
        line = ""
        for x in range(w):
            top, bot = (x, row * 2), (x, row * 2 + 1)
            t, b = inside(*top), inside(*bot)
            if t and b:
                line += "\u001b[38;2;%d;%d;%dm\u001b[48;2;%d;%d;%dm▀" % (*px[top], *px[bot])
            elif t:
                line += "\u001b[49;38;2;%d;%d;%dm▀" % px[top]
            elif b:
                line += "\u001b[49;38;2;%d;%d;%dm▄" % px[bot]
            else:
                line += "\u001b[0m "
        lines.append(line + "\u001b[0m")
    with open(os.path.join(HERE, "logo-angel.ansi"), "w") as f:
        f.write("\n".join(lines) + "\n")


# ---- Mount Fuji logo: drawn big with Pillow, shrunk to half blocks (sun in the theme's accents) ----
FUJI_COLS, FUJI_ROWS = 46, 19



def fuji_logo():
    # The shared Fuji mark (same drawing as the shell's FujiLogo.qml), centered in the logo area
    from PIL import Image
    sys.path.insert(0, os.path.expanduser("~/.config/fuji/system"))
    import fuji_mark
    a1, a2 = theme_accents()
    side = FUJI_ROWS * 2
    small = Image.new("RGBA", (FUJI_COLS, side), (0, 0, 0, 0))
    small.alpha_composite(fuji_mark.draw(side, a1, a2, badge=False, detail=False, width=FUJI_COLS), (0, 0))
    if os.environ.get("FUJI_PREVIEW"):
        small.resize((FUJI_COLS * 10, FUJI_ROWS * 20), Image.NEAREST).save(os.environ["FUJI_PREVIEW"])
    px = small.load()
    lines = []
    for row in range(FUJI_ROWS):
        line = ""
        for x in range(FUJI_COLS):
            t, b = px[x, row * 2], px[x, row * 2 + 1]
            ton, bon = t[3] > 110, b[3] > 110
            if ton and bon:
                line += "\u001b[38;2;%d;%d;%dm\u001b[48;2;%d;%d;%dm▀" % (t[:3] + b[:3])
            elif ton:
                line += "\u001b[49;38;2;%d;%d;%dm▀" % t[:3]
            elif bon:
                line += "\u001b[49;38;2;%d;%d;%dm▄" % b[:3]
            else:
                line += "\u001b[0m "
        lines.append(line + "\u001b[0m")
    with open(os.path.join(HERE, "logo-fuji.ansi"), "w") as f:
        f.write("\n".join(lines) + "\n")


def write(path, cfg):
    with open(os.path.join(HERE, path), "w") as f:
        f.write(f"// Generated by brand.py ({name}). Edit brand.py and re-run it instead of this file.\n")
        json.dump(cfg, f, indent=4, ensure_ascii=False)


write("config.jsonc", config)
fuji_logo()
fuji = dict(config)
fuji["logo"] = {"type": "file-raw", "source": "~/.config/fastfetch/logo-fuji.ansi", "width": FUJI_COLS, "height": FUJI_ROWS,
                "padding": {"top": 1, "left": 1, "right": 3}}
write("config-fuji.jsonc", fuji)
if not os.path.exists(PICTURE):
    # No profile picture: only the rice bowl
    for f in ("config-angel.jsonc", "logo-angel.ansi"):
        try:
            os.remove(os.path.join(HERE, f))
        except FileNotFoundError:
            pass
else:
    picture_logo()
    angel = dict(config)
    angel["logo"] = {
        "type": "file-raw",
        "source": "~/.config/fastfetch/logo-angel.ansi",
        "width": PIC_COLS,
        "height": PIC_ROWS,
        "padding": {"top": 1, "left": 1, "right": 3},
    }
    write("config-angel.jsonc", angel)
print(f"fastfetch config built for {name}")
