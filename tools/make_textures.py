"""Generates Coinwright's art: aged parchment, turned-wood scroll rollers
with brass finials, leather bookmark tabs, a wax seal, ink flourishes and
a brass portrait bezel.

Run:  python3 tools/make_textures.py      (needs Pillow and numpy)
Writes uncompressed 32-bit TGA files (power-of-two sizes) that WoW loads.
Everything is drawn from code, so there is no third-party art in the addon.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = os.path.join(os.path.dirname(__file__), "..", "Coinwright", "Media")
RNG = np.random.default_rng(1460)


# ---------------------------------------------------------------- helpers
def save(arr, name):
    """arr: float RGBA array 0..1, shape (h, w, 4)."""
    img = Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    img.save(os.path.join(OUT, name + ".tga"), rle=False)
    return img


def upscale(grid, w, h):
    return np.asarray(Image.fromarray(grid.astype(np.float32), "F").resize((w, h), Image.BICUBIC))


def fbm(w, h, cells=4, octaves=5, persistence=0.5, stretch=(1, 1)):
    """Fractal value noise in 0..1. stretch=(sx, sy) makes streaky noise."""
    out = np.zeros((h, w), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        cx = max(2, int(cells * 2 ** o / stretch[0]))
        cy = max(2, int(cells * 2 ** o / stretch[1]))
        out += amp * upscale(RNG.random((cy + 1, cx + 1)), w, h)
        total += amp
        amp *= persistence
    out /= total
    return (out - out.min()) / (out.max() - out.min() + 1e-6)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def light(z, L=(-0.45, -0.65, 0.62), spec_power=24.0):
    """Lambert + Blinn specular from a height map (image y points down)."""
    gy, gx = np.gradient(z)
    n = np.dstack([-gx, -gy, np.ones_like(z)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    L = np.array(L, np.float32)
    L /= np.linalg.norm(L)
    H = L + np.array([0, 0, 1], np.float32)
    H /= np.linalg.norm(H)
    diffuse = np.clip(n @ L, 0, 1)
    spec = np.clip(n @ H, 0, 1) ** spec_power
    return diffuse, spec


def lerp(a, b, t):
    a, b = np.array(a, np.float32) / 255, np.array(b, np.float32) / 255
    return a + (b - a) * t[..., None]


def supersampled(w, h, draw_fn, scale=4):
    """Draw with PIL at 4x then shrink, for smooth anti-aliased ink."""
    big = Image.new("L", (w * scale, h * scale), 0)
    draw_fn(ImageDraw.Draw(big), scale)
    return np.asarray(big.resize((w, h), Image.LANCZOS), np.float32) / 255


# ---------------------------------------------------------------- parchment
def parchment(W=1024, H=1024):
    mottle = fbm(W, H, cells=3, octaves=6)
    grain = fbm(W, H, cells=48, octaves=3)
    t = np.clip((mottle - 0.3) * 1.2, 0, 1) * 0.55
    rgb = lerp((240, 226, 188), (198, 162, 106), t)

    # paper fibres: short pale and dark strands
    fib = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(fib)
    for _ in range(2600):
        x, y = RNG.random() * W, RNG.random() * H
        a = RNG.normal(0, 0.5)
        ln = RNG.uniform(4, 18)
        d.line((x, y, x + math.cos(a) * ln, y + math.sin(a) * ln), fill=int(RNG.uniform(60, 160)))
    fib = np.asarray(fib.filter(ImageFilter.GaussianBlur(0.7)), np.float32) / 255
    sign = np.where(fbm(W, H, cells=64, octaves=1) > 0.5, 1, -1)
    rgb *= (1 + fib * 0.05 * sign)[..., None]

    # tide-mark water stains
    stain = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(stain)
    for _ in range(5):
        cx, cy = RNG.uniform(120, W - 120), RNG.uniform(120, H - 120)
        rx, ry = RNG.uniform(50, 150), RNG.uniform(40, 120)
        d.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), outline=110, width=3)
        d.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=None)
    stain = np.asarray(stain.filter(ImageFilter.GaussianBlur(5)), np.float32) / 255
    stain *= fbm(W, H, cells=6, octaves=3)
    rgb = rgb * (1 - stain[..., None] * 0.35) + np.array([0.55, 0.38, 0.18]) * stain[..., None] * 0.35

    # foxing: small rusty age spots
    fox = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(fox)
    for _ in range(90):
        x, y = RNG.uniform(0, W), RNG.uniform(0, H)
        r = RNG.uniform(0.8, 4.5)
        d.ellipse((x - r, y - r, x + r, y + r), fill=int(RNG.uniform(90, 200)))
    fox = np.asarray(fox.filter(ImageFilter.GaussianBlur(1.6)), np.float32) / 255
    rgb = rgb * (1 - fox[..., None] * 0.45) + np.array([0.5, 0.3, 0.12]) * fox[..., None] * 0.45

    # deckled (torn) left and right edges; top and bottom tuck under rollers
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    edge_noise = fbm(1, H, cells=24, octaves=5)[:, 0]
    edge_noise2 = fbm(1, H, cells=24, octaves=5)[:, 0]
    fine = RNG.normal(0, 0.6, H)
    left = 10 + edge_noise * 16 + fine
    right = W - 11 - edge_noise2 * 16 + fine
    dist = np.minimum(xx - left[:, None], right[:, None] - xx)
    alpha = smoothstep(-0.8, 1.2, dist)

    # burnt / darkened, slightly translucent edges
    burn = np.exp(-np.clip(dist, 0, None) / 26) * (0.55 + 0.45 * mottle)
    rgb = rgb * (1 - burn[..., None] * 0.55) + np.array([0.36, 0.22, 0.09]) * burn[..., None] * 0.55
    alpha *= 1 - 0.18 * np.exp(-np.clip(dist, 0, None) / 4)

    # curl shadow where the paper rolls onto the rollers
    topd, botd = yy, (H - 1) - yy
    curl = np.exp(-topd / 34) + np.exp(-botd / 34)
    rgb *= (1 - 0.45 * curl)[..., None]
    rgb += (0.06 * np.exp(-((topd - 46) / 14) ** 2) + 0.06 * np.exp(-((botd - 46) / 14) ** 2))[..., None]

    # paper relief: light the grain so it reads as a surface
    relief = mottle * 6 + grain * 2.2 + fib * 1.2
    diffuse, _ = light(relief, spec_power=1)
    rgb *= (0.82 + 0.25 * diffuse)[..., None]
    rgb *= (1 + (RNG.random((H, W)) - 0.5) * 0.035)[..., None]

    return np.dstack([rgb, alpha])


def shadow(W=256, H=256):
    img = Image.new("L", (W, H), 0)
    ImageDraw.Draw(img).rounded_rectangle((40, 40, W - 40, H - 40), radius=20, fill=255)
    a = np.asarray(img.filter(ImageFilter.GaussianBlur(16)), np.float32) / 255
    return np.dstack([np.zeros((H, W, 3)), a * 0.7])


# ---------------------------------------------------------------- rollers
def roller(W=1024, H=128):
    cy = (H - 1) / 2
    cap = 120
    rod_r = 30.0

    def profile(s):
        """Radius of the brass finial at distance s from the rod's end."""
        r = np.zeros_like(s)
        r = np.where((s >= 0) & (s < 8), 38, r)          # collar
        r = np.where((s >= 8) & (s < 12), 33, r)         # groove
        r = np.where((s >= 12) & (s < 20), 38, r)        # collar
        r = np.where((s >= 20) & (s < 44), 21, r)        # neck
        bulb = np.sqrt(np.clip(33 ** 2 - (s - 66) ** 2, 0, None))
        r = np.maximum(r, bulb)
        tip = np.sqrt(np.clip(10 ** 2 - (s - 106) ** 2, 0, None))
        r = np.maximum(r, np.where(s >= 96, tip, 0))
        r = np.maximum(r, np.where((s >= 96) & (s < 104), 7, 0))
        return r

    xs = np.arange(W, dtype=np.float32)
    s = np.where(xs < cap, cap - xs, np.where(xs >= W - cap, xs - (W - cap - 1), -1))
    radius = np.where(s < 0, rod_r, profile(np.maximum(s, 0)))
    is_brass = s >= 0

    yy = np.arange(H, dtype=np.float32)[:, None] - cy
    R = radius[None, :]
    inside = np.abs(yy) <= R
    z = np.sqrt(np.clip(R ** 2 - yy ** 2, 0, None))
    zs = (z + np.roll(z, 1, 0) + np.roll(z, -1, 0) + np.roll(z, 1, 1) + np.roll(z, -1, 1)) / 5
    diffuse, spec = light(zs, L=(-0.25, -0.75, 0.6), spec_power=30)

    # wood: grain runs along the rod
    grain = fbm(W, H, cells=4, octaves=6, stretch=(10, 0.6))
    rings = 0.5 + 0.5 * np.sin(grain * 38)
    wood = lerp((70, 36, 15), (138, 84, 40), np.clip(grain * 0.7 + rings * 0.3, 0, 1))
    brass = lerp((120, 82, 26), (228, 180, 80), np.clip(diffuse, 0, 1))
    tarnish = fbm(W, H, cells=16, octaves=3)
    brass *= (0.88 + 0.12 * tarnish)[..., None]

    rgb = np.where(is_brass[None, :, None], brass, wood * (0.35 + 0.85 * diffuse)[..., None])
    sp = np.where(is_brass[None, :], spec * 0.85, spec * 0.25)
    rgb = rgb + sp[..., None]
    # darken the very rim of every cylinder for depth
    rim = np.clip(np.abs(yy) / np.maximum(R, 1), 0, 1) ** 6
    rgb *= (1 - 0.5 * rim)[..., None]

    alpha = np.clip(R - np.abs(yy) + 0.5, 0, 1) * inside
    # soft shadow cast onto the paper beneath the rod
    shadow_a = np.clip(1 - np.abs(yy - 8) / (rod_r + 12), 0, 1) ** 2 * 0.45 * (~is_brass[None, :])
    out_a = np.maximum(alpha, shadow_a * (1 - alpha))
    rgb = np.where(alpha[..., None] > 0, rgb, 0)
    return np.dstack([rgb, out_a])


# ---------------------------------------------------------------- leather tab
def tab(W=256, H=64):
    mask = supersampled(W, H, lambda d, k: d.rounded_rectangle((2 * k, 2 * k, (W - 2) * k, (H - 2) * k), radius=12 * k, fill=255))
    leather = fbm(W, H, cells=24, octaves=4)
    pores = fbm(W, H, cells=96, octaves=1)
    rgb = lerp((70, 20, 14), (128, 40, 26), leather * 0.8 + pores * 0.2)
    inset = np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(9)).filter(ImageFilter.GaussianBlur(3)), np.float32) / 255
    height = inset * 3 + leather * 0.6
    diffuse, spec = light(height, spec_power=12)
    rgb = rgb * (0.55 + 0.6 * diffuse)[..., None] + (spec * 0.12)[..., None]

    def stitches(d, k):
        m = 8 * k
        x0, y0, x1, y1 = m, m, W * k - m, H * k - m
        dash, gap = 7 * k, 5 * k
        for (ax, ay, bx, by) in ((x0, y0, x1, y0), (x1, y0, x1, y1), (x1, y1, x0, y1), (x0, y1, x0, y0)):
            length = math.hypot(bx - ax, by - ay)
            n = int(length // (dash + gap))
            for i in range(n):
                t0 = i * (dash + gap) / length
                t1 = (i * (dash + gap) + dash) / length
                d.line((ax + (bx - ax) * t0, ay + (by - ay) * t0, ax + (bx - ax) * t1, ay + (by - ay) * t1), fill=255, width=2 * k)

    st = supersampled(W, H, stitches)
    rgb = rgb * (1 - st[..., None]) + np.array([0.86, 0.68, 0.32]) * st[..., None]
    return np.dstack([rgb, mask])


# ---------------------------------------------------------------- wax seal
def wax_seal(S=128):
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    c = (S - 1) / 2
    ang = np.arctan2(yy - c, xx - c)
    r = np.hypot(xx - c, yy - c)
    wobble = np.zeros_like(ang)
    for f in range(3, 14):  # periodic, so the edge has no seam
        wobble += np.sin(ang * f + RNG.uniform(0, 6.28)) * RNG.uniform(0.2, 1.0) / f ** 0.6
    edge = 52 + wobble * 2.2
    mask = np.clip(edge - r + 0.5, 0, 1)
    dome = np.sqrt(np.clip(1 - (r / edge) ** 2, 0, 1)) * 10
    ring = np.exp(-((r - 44) / 2.5) ** 2) * 2.0

    glyph = Image.new("L", (S, S), 0)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf", 64)
        ImageDraw.Draw(glyph).text((c, c + 2), "C", font=font, fill=255, anchor="mm")
    except OSError:
        ImageDraw.Draw(glyph).ellipse((c - 18, c - 18, c + 18, c + 18), outline=255, width=8)
    glyph = np.asarray(glyph.filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255
    height = dome - ring + glyph * 2.6 + fbm(S, S, cells=8, octaves=3) * 1.5
    diffuse, spec = light(height, spec_power=40)
    rgb = lerp((95, 10, 10), (175, 28, 22), np.clip(diffuse, 0, 1)) + (spec * 0.55)[..., None]
    return np.dstack([rgb, mask])


# ---------------------------------------------------------------- ink work
INK = np.array([0.24, 0.14, 0.06])


def ink_layer(a, strength=0.9):
    return np.dstack([np.broadcast_to(INK, a.shape + (3,)), a * strength])


def spiral(d, k, cx, cy, r0, turns, direction, width):
    pts = []
    steps = int(120 * turns)
    for i in range(steps + 1):
        t = i / steps
        a = direction * t * turns * 2 * math.pi
        r = r0 * (1 - t * 0.85)
        pts.append(((cx + math.cos(a) * r) * k, (cy + math.sin(a) * r) * k))
    for i in range(len(pts) - 1):
        w = max(1, int(width * k * (1 - i / len(pts) * 0.7)))
        d.line((pts[i], pts[i + 1]), fill=255, width=w)


def divider(W=512, H=32):
    def draw(d, k):
        mid = H / 2
        # tapered rule
        for i in range(W // 2 - 28):
            w = 2.4 * (i / (W / 2)) + 0.4
            for sx in (W / 2 - 28 - i, W / 2 + 28 + i):
                d.ellipse(((sx - w / 2) * k, (mid - w / 2) * k, (sx + w / 2) * k, (mid + w / 2) * k), fill=255)
        # centre diamond and curls
        c = W / 2
        d.polygon([((c - 9) * k, mid * k), (c * k, (mid - 7) * k), ((c + 9) * k, mid * k), (c * k, (mid + 7) * k)], fill=255)
        spiral(d, k, c - 20, mid - 1, 8, 1.2, 1, 1.8)
        spiral(d, k, c + 20, mid - 1, 8, 1.2, -1, 1.8)
    a = supersampled(W, H, draw)
    return ink_layer(a)


def corner(S=128):
    def draw(d, k):
        # an L-shaped flourish with curled ends, for the top-left corner
        for i in range(100):
            w = 3.4 - i / 40
            d.ellipse(((14 + i - w) * k, (14 - w) * k, (14 + i + w) * k, (14 + w) * k), fill=255)
            d.ellipse(((14 - w) * k, (14 + i - w) * k, (14 + w) * k, (14 + i + w) * k), fill=255)
        spiral(d, k, 34, 30, 16, 1.4, 1, 3)
        spiral(d, k, 30, 34, 16, 1.4, -1, 3)
        d.ellipse((10 * k, 10 * k, 18 * k, 18 * k), fill=255)
    return ink_layer(supersampled(S, S, draw), 0.8)


def bezel(S=128):
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    c = (S - 1) / 2
    r = np.hypot(xx - c, yy - c)
    Rm, w = 55.0, 7.5
    z = np.sqrt(np.clip(w ** 2 - (r - Rm) ** 2, 0, None))
    diffuse, spec = light(z, spec_power=30)
    rgb = lerp((105, 70, 20), (232, 188, 90), np.clip(diffuse, 0, 1)) + (spec * 0.7)[..., None]
    alpha = np.clip(w - np.abs(r - Rm) + 0.5, 0, 1)
    # soft inner shadow over the portrait
    inner = np.clip(1 - (Rm - w - r) / 6, 0, 1) * (r < Rm - w) * 0.55
    a = np.maximum(alpha, inner)
    rgb = np.where(alpha[..., None] > 0, rgb, 0)
    return np.dstack([rgb, a])


def arrow(S=128):
    """A gilded compass arrow pointing straight up, with an ink outline."""
    yy, xx = np.mgrid[0:S, 0:S].astype(float)
    c = (S - 1) / 2
    x = (xx - c) / (S / 2) * 1.4    # room to spin without clipping the corners
    y = (c - yy) / (S / 2) * 1.4
    # arrowhead: a chevron with a notch at the back
    tip, back, notch, half = 0.92, -0.80, -0.38, 0.70
    edge = (tip - y) / (tip - back) * half          # half-width at this height
    inside = (np.abs(x) < edge) & (y < tip) & (y > back)
    notch_line = back + (notch - back) * (1 - np.abs(x) / half)
    inside &= y > notch_line
    # distance-ish field for a bevel: how far inside the side edges we are
    side = (edge - np.abs(x)) * 6
    bottom = (y - notch_line) * 6
    d = np.clip(np.minimum(side, bottom), 0, 1)
    ridge = 1 - np.abs(x) / np.maximum(edge, 1e-3)    # raised spine down the middle
    shade = np.clip(0.35 + 0.65 * ridge * np.where(x < 0, 1.0, 0.7), 0, 1)
    rgb = lerp((120, 78, 18), (250, 208, 110), shade * d + (1 - d) * 0.2)
    ink = np.zeros_like(x)
    # outline: grow the shape a little and paint ink where only the grown one is
    grown_edge = edge + 0.07
    grown = (np.abs(x) < grown_edge) & (y < tip + 0.08) & (y > back - 0.06) & (y > notch_line - 0.08)
    ink = grown & ~inside
    out = np.where(inside[..., None], rgb, np.where(ink[..., None], np.array([45, 26, 8]) / 255.0, 0))
    a = np.where(inside | ink, 1.0, 0.0)
    return np.dstack([out, a])


def glow(S=128):
    """A soft golden disc for highlighting farming areas on the minimap."""
    yy, xx = np.mgrid[0:S, 0:S].astype(float)
    c = (S - 1) / 2
    r = np.hypot(xx - c, yy - c) / (S / 2)
    a = np.clip(1 - r, 0, 1) ** 0.6 * 0.9
    rim = np.exp(-((r - 0.92) / 0.05) ** 2) * 0.6
    a = np.clip(np.where(r <= 1, a * 0.55 + rim, 0), 0, 1)
    rgb = np.ones((S, S, 3)) * np.array([1.0, 0.82, 0.35])
    return np.dstack([rgb, a])


def dot(S=32):
    """A solid gold bead with a dark rim, for paths on the minimap."""
    yy, xx = np.mgrid[0:S, 0:S].astype(float)
    c = (S - 1) / 2
    r = np.hypot(xx - c, yy - c) / (S / 2)
    a = np.clip((1 - r) * 8, 0, 1)
    inner = np.clip((0.7 - r) * 8, 0, 1)[..., None]
    rgb = inner * np.array([1.0, 0.85, 0.3]) + (1 - inner) * np.array([0.15, 0.08, 0.02])
    return np.dstack([rgb, a])


if __name__ == "__main__":
    import sys
    if "--arrow" in sys.argv:
        save(arrow(), "Arrow")
        save(glow(), "Glow")
        save(dot(), "Dot")
        sys.exit(0)
    os.makedirs(OUT, exist_ok=True)
    save(parchment(), "Parchment")
    save(shadow(), "Shadow")
    save(roller(), "Roller")
    save(tab(), "Tab")
    save(wax_seal(), "WaxSeal")
    save(divider(), "Divider")
    save(corner(), "Corner")
    save(bezel(), "Ring")
    save(arrow(), "Arrow")
    save(glow(), "Glow")
    save(dot(), "Dot")
    print("textures written to", os.path.abspath(OUT))
