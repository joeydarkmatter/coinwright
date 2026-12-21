# Draws the few pieces of art Coinwright ships itself (1.10.0). Everything
# else on the HUD is the game's own textures, read in game with SetTexture.
#   Media/HudArrow.tga   the faceted gold travel arrow (no background)
#   Media/Gem1-4.tga     the hex order gems (gold, purple, blue, green)
# Run: python3 tools/make_hud_art.py   (needs Pillow)
from PIL import Image, ImageDraw, ImageFilter
import math, os

OUT = os.path.join(os.path.dirname(__file__), '..', 'Coinwright', 'Media')


def arrow(size):
    S = size * 4
    im = Image.new('RGBA', (S, S)); d = ImageDraw.Draw(im)
    cx = S / 2
    # leave room round the edge for the glow, and point straight up
    tip = (cx, S * 0.10); bl = (S * 0.18, S * 0.86); br = (S * 0.82, S * 0.86); notch = (cx, S * 0.63)
    d.polygon([tip, notch, bl], fill=(255, 236, 170, 255))      # lit face
    d.polygon([tip, br, notch], fill=(196, 126, 28, 255))       # shade face
    i_tip = (cx, S * 0.23); i_l = (S * 0.31, S * 0.76); i_r = (S * 0.69, S * 0.76); i_n = (cx, S * 0.595)
    d.polygon([i_tip, i_n, i_l], fill=(255, 216, 100, 255))
    d.polygon([i_tip, i_r, i_n], fill=(160, 96, 16, 255))
    d.line([tip, notch], fill=(255, 250, 225, 255), width=int(S * 0.012))
    d.line([tip, bl, notch, br, tip], fill=(60, 30, 0, 255), width=int(S * 0.018), joint='curve')
    im = im.resize((size, size), Image.LANCZOS)
    glow = Image.new('RGBA', (size, size), (255, 190, 80, 0))
    glow.putalpha(im.getchannel('A').filter(ImageFilter.GaussianBlur(size * 0.07)).point(lambda v: int(v * 0.8)))
    out = Image.new('RGBA', (size, size)); out.alpha_composite(glow); out.alpha_composite(im)
    return out


GEMS = {1: ((255, 236, 150), (120, 70, 0)), 2: ((214, 186, 255), (60, 20, 120)),
        3: ((190, 225, 255), (10, 50, 120)), 4: ((200, 255, 200), (10, 80, 30))}


def gem(n, size):
    light, dark = GEMS[n]
    S = size * 4
    im = Image.new('RGBA', (S, S)); d = ImageDraw.Draw(im)
    cx = cy = S / 2; r = S * 0.47
    hexa = lambda rr: [(cx + rr * math.cos(math.radians(a)), cy + rr * math.sin(math.radians(a))) for a in range(-90, 270, 60)]
    d.polygon(hexa(r), fill=(10, 8, 6, 255))
    p2 = hexa(r * 0.84)
    for i in range(6):  # faceted: each slice lit by its angle
        k = [1.0, 0.85, 0.55, 0.4, 0.55, 0.85][i]
        c = tuple(int(light[j] * k + dark[j] * (1 - k)) for j in range(3))
        d.polygon([(cx, cy), p2[i], p2[(i + 1) % 6]], fill=c + (255,))
    d.polygon(hexa(r * 0.5), fill=light + (255,))
    return im.resize((size, size), Image.LANCZOS)


def save(im, name):
    im.save(os.path.join(OUT, name), format='TGA', rle=False)


if __name__ == '__main__':
    save(arrow(128), 'HudArrow.tga')
    for n in GEMS:
        save(gem(n, 64), 'Gem%d.tga' % n)
    print('done')
