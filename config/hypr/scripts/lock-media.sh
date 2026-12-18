#!/usr/bin/env bash
# Lock screen "now playing":  lock-media.sh title|artist|art|card
# Reads the built-in Quickshell player (mpv socket) first, then any MPRIS player (playerctl).
# `art` prints a path to the cover (downloaded/cached), or a transparent image when there's none.
field="${1:-title}"
cache="$HOME/.cache/quickshell"
mkdir -p "$cache"
blank="$cache/lock-blank.png"
[ -f "$blank" ] || python3 -c "import zlib,struct,sys
def c(t,d): return struct.pack('>I',len(d))+t+d+struct.pack('>I',zlib.crc32(t+d)&0xffffffff)
sys.stdout.buffer.write(b'\x89PNG\r\n\x1a\n'+c(b'IHDR',struct.pack('>IIBBBBB',1,1,8,6,0,0,0))+c(b'IDAT',zlib.compress(b'\x00\x00\x00\x00\x00'))+c(b'IEND',b''))" >"$blank"

title="" artist="" art=""
# Built-in player
sock=$(python3 -c "import json,os; print(json.load(open(os.environ['XDG_RUNTIME_DIR']+'/qs-player.json')).get('socket',''))" 2>/dev/null)
if [ -n "$sock" ] && [ -S "$sock" ]; then
    read -r title < <(python3 - "$sock" <<'PY' 2>/dev/null
import json, socket, sys
s = socket.socket(socket.AF_UNIX); s.settimeout(0.5); s.connect(sys.argv[1])
s.send(b'{"command":["get_property","media-title"]}\n')
print(json.loads(s.recv(65536).split(b"\n")[0]).get("data", ""))
PY
)
    artist=$(python3 -c "import json,os; print(json.load(open(os.environ['XDG_RUNTIME_DIR']+'/qs-player.json')).get('source',''))" 2>/dev/null)
    # Local song: its embedded cover art (extracted once per song)
    path=$(python3 - "$sock" <<'PY' 2>/dev/null
import json, socket, sys
s = socket.socket(socket.AF_UNIX); s.settimeout(0.5); s.connect(sys.argv[1])
s.send(b'{"command":["get_property","path"]}\n')
print(json.loads(s.recv(65536).split(b"\n")[0]).get("data", ""))
PY
)
    if [ -f "$path" ]; then
        cover="$cache/lock-cover.jpg"
        if [ "$(cat "$cache/lock-cover.src" 2>/dev/null)" != "$path" ]; then
            rm -f "$cover"
            # Square crop, so a wide cover doesn't run under the title
            ffmpeg -loglevel error -y -i "$path" -an -frames:v 1 -vf "crop='min(iw,ih)':'min(iw,ih)',scale=256:256" "$cover" 2>/dev/null
            echo "$path" >"$cache/lock-cover.src"
        fi
        [ -s "$cover" ] && art="file://$cover"
    fi
fi
# Otherwise whatever MPRIS player is playing
if [ -z "$title" ] && [ "$(playerctl status 2>/dev/null)" = Playing ]; then
    title=$(playerctl metadata --format '{{title}}' 2>/dev/null)
    artist=$(playerctl metadata --format '{{artist}}' 2>/dev/null)
    art=$(playerctl metadata --format '{{mpris:artUrl}}' 2>/dev/null)
fi

# The cover as a local file (or nothing)
cover_file() {
    case "$art" in
        file://*) echo "${art#file://}" ;;
        http*) out="$cache/lock-art.jpg"
               [ "$(cat "$cache/lock-art.url" 2>/dev/null)" = "$art" ] || {
                   curl -sfL -m 3 -o "$out.src" "$art" &&
                   ffmpeg -loglevel error -y -i "$out.src" -frames:v 1 -vf "crop='min(iw,ih)':'min(iw,ih)',scale=256:256" "$out" &&
                   echo "$art" >"$cache/lock-art.url"; }
               [ -s "$out" ] && echo "$out" ;;
    esac
}

case "$field" in
    card)
        # The whole "now playing" card as one image (so it can vanish when nothing plays)
        [ -z "$title" ] && { echo "$blank"; exit; }
        key=$(printf '%s|%s' "$title" "$artist" | md5sum | cut -c1-10)
        card="$cache/lock-card-$key.png"
        [ -f "$card" ] || { rm -f "$cache"/lock-card-*.png; python3 - "$card" "$title" "$artist" "$(cover_file)" <<'PY' 2>/dev/null
import sys, json, os
from PIL import Image, ImageDraw, ImageFont
out, title, artist, cover = sys.argv[1:5]
import re
strip = lambda t: re.sub(r"[\U0001F000-\U0001FAFF\u2600-\u27BF\uFE0F\u200D]", "", t).replace("  ", " ").strip()
title, artist = strip(title), strip(artist)
K = 2  # drawn at 2× for crisp text
W, H = 400 * K, 96 * K
img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
d.rounded_rectangle([0, 0, W - 1, H - 1], radius=24 * K, fill=(255, 255, 255, 46), outline=(255, 255, 255, 90), width=K)
try:
    acc = json.load(open(os.path.expanduser("~/.config/fuji/settings.json")))["theme"]["accent"].lstrip("#")
    accent = tuple(int(acc[i:i + 2], 16) for i in (0, 2, 4))
except Exception:
    accent = (51, 204, 255)
x0 = 14 * K
art = 68 * K
if cover and os.path.exists(cover):
    c = Image.open(cover).convert("RGB").resize((art, art))
    m = Image.new("L", (art, art), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, art - 1, art - 1], radius=16 * K, fill=255)
    img.paste(c, (x0, (H - art) // 2), m)
else:
    d.rounded_rectangle([x0, (H - art) // 2, x0 + art, (H + art) // 2], radius=16 * K, fill=accent + (60,))
    d.text((x0 + art // 2, H // 2), "♪", fill=accent + (255,), anchor="mm", font=ImageFont.truetype("DejaVuSans.ttf", 30 * K))
font = os.path.expanduser("~/.local/share/fonts/InterVariable.ttf")
def f(size, weight):
    ft = ImageFont.truetype(font, size * K)
    try: ft.set_variation_by_name(weight)
    except Exception: pass
    return ft
tx = x0 + art + 16 * K
maxw = W - tx - 16 * K
def fit(text, ft):
    while text and d.textlength(text, font=ft) > maxw:
        text = text[:-2] + "…" if not text.endswith("…") else text[:-2] + "…"
    return text
d.text((tx, 22 * K), "NOW PLAYING", fill=accent + (255,), font=f(10, "Bold"))
d.text((tx, 38 * K), fit(title, f(15, "Bold")), fill=(240, 243, 255, 255), font=f(15, "Bold"))
d.text((tx, 60 * K), fit(artist, f(12, "Regular")), fill=(255, 255, 255, 215), font=f(12, "Regular"))
img.save(out)
PY
        }
        [ -f "$card" ] && echo "$card" || echo "$blank"
        ;;
    title) echo "${title:0:52}" ;;
    artist) echo "${artist:0:52}" ;;
    art)
        out="$cache/lock-art.jpg"
        if [ -z "$title" ]; then echo "$blank"; exit; fi
        case "$art" in
            file://*) echo "${art#file://}" ;;
            http*) [ "$(cat "$cache/lock-art.url" 2>/dev/null)" = "$art" ] || {
                       curl -sfL -m 3 -o "$out.src" "$art" &&
                       ffmpeg -loglevel error -y -i "$out.src" -frames:v 1 -vf "crop='min(iw,ih)':'min(iw,ih)',scale=256:256" "$out" &&
                       echo "$art" >"$cache/lock-art.url"; }
                   [ -s "$out" ] && echo "$out" || echo "$blank" ;;
            *) echo "$blank" ;;
        esac
        ;;
esac
