"""The Fuji mark drawn with Pillow: same geometry as FujiLogo.qml (100 × 100 units).

    draw(size, accent, accent2, badge=True, detail=None) -> RGBA Image (size × size)

Used by fuji-assets.py (lock screen badge) and ~/.config/fastfetch/brand.py (terminal logo).
"""
import math

from PIL import Image, ImageDraw


def _quad(p0, c, p1, n=24):
    return [tuple((1 - t) ** 2 * p0[k] + 2 * (1 - t) * t * c[k] + t * t * p1[k] for k in (0, 1))
            for t in (i / n for i in range(1, n + 1))]


def _cubic(p0, c1, c2, p1, n=48):
    return [tuple((1 - t) ** 3 * p0[k] + 3 * (1 - t) ** 2 * t * c1[k] + 3 * (1 - t) * t * t * c2[k] + t ** 3 * p1[k] for k in (0, 1))
            for t in (i / n for i in range(1, n + 1))]


def _arc(cx, cy, r, a0, a1, n=24):
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n)))
            for i in range(1, n + 1)]


# Outline pieces (units)
LEFT = _cubic((0, 72), (16, 62), (30, 46), (38, 37))
CRATER = _quad((38, 37), (39.5, 34.5), (42, 34)) + [(58, 34)] + _quad((58, 34), (60.5, 34.5), (62, 37))
RIGHT = _cubic((62, 37), (70, 46), (84, 62), (100, 72))
BOTTOM = _arc(72, 72, 28, 0, 90) + [(28, 100)] + _arc(28, 72, 28, 90, 180)
MOUNTAIN = [(0, 72)] + LEFT + CRATER + RIGHT + BOTTOM
SHADE = [(51, 34), (58, 34)] + _quad((58, 34), (60.5, 34.5), (62, 37)) + RIGHT + _arc(72, 72, 28, 0, 90) + [(60, 100)] \
    + _cubic((60, 100), (56, 78), (52, 54), (51, 34))
_TEETH_R = [(69, 48.5), (64, 54), (58.5, 47.5), (53, 55)]
SNOW = [(25.12, 51)] + _cubic((25.12, 51), (30.27, 45.74), (34.66, 40.76), (38, 37)) + CRATER \
    + _cubic((62, 37), (65.34, 40.76), (69.73, 45.74), (74.88, 51)) + _TEETH_R \
    + [(47, 47.5), (41.5, 54), (36, 48), (30.5, 53)]
SNOW_SHADE = [(51, 34), (58, 34)] + _quad((58, 34), (60.5, 34.5), (62, 37)) \
    + _cubic((62, 37), (65.34, 40.76), (69.73, 45.74), (74.88, 51)) + _TEETH_R + _quad((53, 55), (51.5, 44), (51, 34))
SUN = (74, 24, 12)
MIST = ((12, 42, 74), (50, 58, 74), (34, 70, 84), (77, 86, 84))


def draw(size, accent, accent2, badge=True, detail=None, mist_width=3.0, width=None):
    """accent / accent2: (r, g, b). Drawn at 4× and scaled down for smooth edges.
    width (mark only, not badge): a wider canvas than `size`; the slopes keep going to its edges
    and the mountain gets a broad flat base instead of the tile's rounded corners."""
    if detail is None:
        detail = size >= 64
    width = size if badge or not width else width
    S = size * 4
    SW = width * 4
    u = S / 100
    pad = (SW - S) / 2 / u  # extra units on each side

    def P(pts):
        return [((x + pad) * u, y * u) for x, y in pts]

    def vgrad(top, bot, y0, y1):
        g = Image.new("RGBA", (SW, S))
        gd = ImageDraw.Draw(g)
        for y in range(S):
            t = min(1, max(0, (y / u - y0) / (y1 - y0)))
            gd.line([(0, y), (SW, y)], fill=tuple(round(top[k] + (bot[k] - top[k]) * t) for k in range(4)))
        return g

    def layer(pts, fill):
        lay = Image.new("RGBA", (SW, S), (0, 0, 0, 0))
        m = Image.new("L", (SW, S), 0)
        ImageDraw.Draw(m).polygon(P(pts), fill=255)
        lay.paste(fill if isinstance(fill, Image.Image) else Image.new("RGBA", (SW, S), fill), (0, 0), m)
        return lay

    img = Image.new("RGBA", (SW, S), (0, 0, 0, 0))
    if badge:
        tile = Image.new("RGBA", (S, S))
        td = ImageDraw.Draw(tile)
        for x in range(S):
            t = x / (S - 1)
            td.line([(x, 0), (x, S)], fill=tuple(round(accent[k] + (accent2[k] - accent[k]) * t) for k in range(3)) + (255,))
        tile = Image.alpha_composite(tile, vgrad((255, 255, 255, 61), (255, 255, 255, 0), 0, 50))
        mask = Image.new("L", (S, S), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.28), fill=255)
        img.paste(tile, (0, 0), mask)

    cx, cy, r = SUN
    cx += pad
    sun = Image.new("RGBA", (SW, S), (0, 0, 0, 0))
    if badge:
        ImageDraw.Draw(sun).ellipse([cx * u - r * u, cy * u - r * u, cx * u + r * u, cy * u + r * u], fill=(255, 255, 255, 235))
    else:
        m = Image.new("L", (SW, S), 0)
        ImageDraw.Draw(m).ellipse([cx * u - r * u, cy * u - r * u, cx * u + r * u, cy * u + r * u], fill=255)
        sun.paste(vgrad(tuple(accent2) + (255,), tuple(accent) + (255,), cy - r, cy + r), (0, 0), m)
    img = Image.alpha_composite(img, sun)

    if badge:  # dark silhouette against the bright tile
        ink2, ink = (43, 46, 71, 245), (15, 15, 26, 245)
    else:      # on its own (terminal): a deep shade of the theme color, lighter at the peak
        mix = lambda base, t: tuple(round(base[k] + (accent[k] - base[k]) * t) for k in range(3)) + (255,)
        ink2, ink = mix((30, 32, 58), 0.55), mix((14, 14, 26), 0.22)
    mountain, shade = MOUNTAIN, SHADE
    if not badge:
        # broad flat base: the slopes run on (same direction) to the canvas edges, then straight down
        e = pad + 6
        foot_r = [(100 + e, 72 + e * 0.62), (100 + e, 100)]
        mountain = [(-e, 100), (-e, 72 + e * 0.62), (0, 72)] + LEFT + CRATER + RIGHT + foot_r
        shade = [(51, 34), (58, 34)] + _quad((58, 34), (60.5, 34.5), (62, 37)) + RIGHT + foot_r + [(60, 100)] \
            + _cubic((60, 100), (56, 78), (52, 54), (51, 34))
    img = Image.alpha_composite(img, layer(mountain, vgrad(ink2, ink, 34, 100)))
    img = Image.alpha_composite(img, layer(shade, (0, 0, 0, 66)))
    img = Image.alpha_composite(img, layer(SNOW, (255, 255, 255, 255)))
    img = Image.alpha_composite(img, layer(SNOW_SHADE, (207, 216, 238, 255)))
    if detail:
        lay = Image.new("RGBA", (SW, S), (0, 0, 0, 0))
        ld = ImageDraw.Draw(lay)
        h = mist_width / 2
        for x0, x1, y in MIST:
            ld.rounded_rectangle([(x0 + pad - h) * u, (y - h) * u, (x1 + pad + h) * u, (y + h) * u], radius=h * u, fill=(255, 255, 255, 87))
        img = Image.alpha_composite(img, lay)
    return img.resize((width, size), Image.LANCZOS)
