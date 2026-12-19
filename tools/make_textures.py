"""Generates Coinwright's art (parchment, scroll rollers, ring, divider, tab).

Run:  python3 tools/make_textures.py
Writes uncompressed 32-bit TGA files (power-of-two sizes) that WoW can load.
Everything is drawn from code, so there is no third-party art in the addon.
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "Coinwright", "Media")
random.seed(1460)


def save(img, name):
    img.save(os.path.join(OUT, name + ".tga"), rle=False)


def parchment(size=512):
    base = (226, 204, 156)
    img = Image.new("RGB", (size, size), base)
    px = img.load()
    # fine grain
    for y in range(size):
        for x in range(size):
            n = random.randint(-9, 9)
            r, g, b = px[x, y]
            px[x, y] = (r + n, g + n, b + int(n * 0.8))
    # blotchy stains
    stains = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(stains)
    for _ in range(40):
        cx, cy = random.randint(0, size), random.randint(0, size)
        rad = random.randint(15, 90)
        d.ellipse((cx - rad, cy - rad, cx + rad, cy + rad), fill=random.randint(10, 35))
    stains = stains.filter(ImageFilter.GaussianBlur(25))
    dark = Image.new("RGB", (size, size), (150, 110, 60))
    img = Image.composite(dark, img, stains)
    # darkened, burnt edges
    edge = Image.new("L", (size, size), 0)
    ep = edge.load()
    for y in range(size):
        for x in range(size):
            dx = min(x, size - 1 - x) / (size / 2)
            dy = min(y, size - 1 - y) / (size / 2)
            dist = min(dx, dy)
            v = max(0.0, 1.0 - dist / 0.22)
            ep[x, y] = int(200 * v ** 1.8)
    edge = edge.filter(ImageFilter.GaussianBlur(6))
    burnt = Image.new("RGB", (size, size), (95, 60, 25))
    img = Image.composite(burnt, img, edge)
    return img.convert("RGBA")


def roller(w=512, h=64):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    cap = 34
    for x in range(w):
        for y in range(h):
            t = (y - h / 2) / (h / 2)  # -1..1 across the rod
            if x < cap or x >= w - cap:
                # gold end caps (round knobs)
                cx = cap / 2 if x < cap else w - cap / 2
                dist = math.hypot((x - cx) / (cap / 2), t)
                if dist <= 1:
                    shade = 1 - 0.55 * (t + 0.3) ** 2
                    px[x, y] = (int(215 * shade), int(165 * shade), int(55 * shade), 255)
            elif abs(t) <= 0.62:
                tt = t / 0.62
                shade = 1 - 0.6 * (tt + 0.35) ** 2
                grain = 0.9 + 0.1 * math.sin(x * 0.21 + math.sin(y * 0.7) * 2)
                s = max(0.25, shade) * grain
                px[x, y] = (int(120 * s), int(72 * s), int(34 * s), 255)
    return img


def ring(size=128):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = img.load()
    c = (size - 1) / 2
    for y in range(size):
        for x in range(size):
            d = math.hypot(x - c, y - c) / c
            if 0.80 <= d <= 0.98:
                k = 1 - abs(d - 0.89) / 0.09
                s = 0.6 + 0.4 * k
                a = 255 if 0.82 <= d <= 0.96 else 140
                px[x, y] = (int(200 * s), int(150 * s), int(50 * s), a)
    return img


def divider(w=256, h=16):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    ink = (70, 42, 18, 230)
    mid = h // 2
    for x in range(8, w - 8):
        fade = min(1.0, min(x - 8, w - 9 - x) / 60)
        d.point((x, mid), fill=(ink[0], ink[1], ink[2], int(ink[3] * fade)))
        d.point((x, mid + 1), fill=(ink[0], ink[1], ink[2], int(110 * fade)))
    cx = w // 2
    d.polygon([(cx - 7, mid), (cx, mid - 5), (cx + 7, mid), (cx, mid + 6)], fill=(150, 100, 30, 255), outline=ink)
    return img


def tab(w=128, h=32):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((1, 1, w - 2, h - 2), radius=7, fill=(205, 180, 130, 255), outline=(90, 58, 26, 255), width=2)
    d.line((6, h - 6, w - 7, h - 6), fill=(150, 115, 70, 160))
    return img


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save(parchment(), "Parchment")
    save(roller(), "Roller")
    save(ring(), "Ring")
    save(divider(), "Divider")
    save(tab(), "Tab")
    print("textures written to", os.path.abspath(OUT))
