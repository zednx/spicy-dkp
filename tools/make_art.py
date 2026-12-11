"""Generates the Spicy Loot Rolls logo from code (needs Pillow).

    python3 tools/make_art.py

Writes:
  docs/logo.png       1024px square project logo (CurseForge, GitHub)
  docs/logo-400.png   400px logo for sites with small upload limits
  SpicyLootRolls/Media/Logo.tga   64px, the addon's icon in the game's AddOns list (.toc IconTexture)

Same tile and chilli as Spicy Kill Streaks and Spicy Side Quests (copied from SKS's
tools/make_art.py), with two gold dice for the rolls.
"""
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent


def bezier(p0, p1, p2, p3, n=80):
    pts = []
    for i in range(n + 1):
        t = i / n
        a, b, c, d = (1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3
        pts.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return pts


def odd(n):
    n = max(3, int(round(n)))
    return n if n % 2 else n + 1


def draw_chilli(S):
    """Chilli on a transparent S x S canvas. Designed on a 512 grid, scaled by k."""
    k = S / 512
    P = lambda *pts: [(x * k, y * k) for x, y in pts]  # noqa: E731
    B = lambda a, b, c, d, n=80: bezier(*P(a, b, c, d), n)  # noqa: E731

    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    def layer(points, fill, blur=0):
        lay = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        ImageDraw.Draw(lay).polygon(points, fill=fill)
        if blur:
            lay = lay.filter(ImageFilter.GaussianBlur(blur * k))
        return lay

    body = B((350, 150), (470, 260), (360, 470), (95, 445)) + B((95, 445), (300, 400), (330, 260), (245, 175)) + B((245, 175), (275, 130), (320, 125), (350, 150), 20)

    outline = layer(body, (40, 6, 6, 255)).filter(ImageFilter.MaxFilter(odd(17 * k)))
    img.alpha_composite(outline)
    img.alpha_composite(layer(body, (214, 32, 28, 255)))
    shade = B((392, 250), (400, 380), (300, 450), (110, 440)) + B((110, 440), (290, 415), (360, 330), (392, 250), 30)
    img.alpha_composite(layer(shade, (150, 14, 16, 200), blur=6))
    gloss = B((300, 190), (360, 220), (360, 300), (318, 340), 30) + B((318, 340), (335, 290), (330, 230), (300, 190), 30)
    img.alpha_composite(layer(gloss, (255, 190, 170, 210), blur=4))

    calyx = P((225, 165), (260, 120), (300, 108), (345, 118), (372, 150), (340, 160), (300, 150), (262, 172))
    img.alpha_composite(layer(calyx, (16, 40, 10, 255)).filter(ImageFilter.MaxFilter(odd(13 * k))))
    d = ImageDraw.Draw(img)
    d.polygon(calyx, fill=(70, 160, 40, 255))
    stem = B((300, 112), (295, 70), (320, 40), (365, 35), 40)
    for w, col in ((30 * k, (16, 40, 10, 255)), (18 * k, (90, 175, 50, 255))):
        d.line(stem, fill=col, width=int(w), joint="curve")
        for p in (stem[0], stem[-1]):
            d.ellipse((p[0] - w / 2, p[1] - w / 2, p[0] + w / 2, p[1] + w / 2), fill=col)
    return img



def draw_die(S, face):
    """A chunky gold die with a dark outline, a soft glow and dark pips (512 grid), face 1-6."""
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    k = S / 512
    box = (86 * k, 86 * k, 426 * k, 426 * k)
    rad = int(70 * k)

    def shape(fill, grow=0):
        lay = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        ImageDraw.Draw(lay).rounded_rectangle(box, radius=rad, fill=fill)
        if grow:
            lay = lay.filter(ImageFilter.MaxFilter(odd(grow * k)))
        return lay

    img.alpha_composite(shape((255, 190, 40, 150), 41).filter(ImageFilter.GaussianBlur(26 * k)))
    img.alpha_composite(shape((70, 40, 0, 255), 29))
    img.alpha_composite(shape((255, 209, 0, 255)))
    # a darker lower edge for depth, and the top highlight, as on the SKS skull
    shade = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(shade).rounded_rectangle((86 * k, 300 * k, 426 * k, 426 * k), radius=rad, fill=(200, 130, 0, 150))
    img.alpha_composite(shade.filter(ImageFilter.GaussianBlur(14 * k)))
    hl = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(hl).ellipse((150 * k, 104 * k, 330 * k, 180 * k), fill=(255, 245, 190, 150))
    img.alpha_composite(hl.filter(ImageFilter.GaussianBlur(12 * k)))
    d = ImageDraw.Draw(img)
    lo, mid, hi = 170, 256, 342
    spots = {
        1: [(mid, mid)], 2: [(lo, lo), (hi, hi)], 3: [(lo, lo), (mid, mid), (hi, hi)],
        4: [(lo, lo), (hi, lo), (lo, hi), (hi, hi)], 5: [(lo, lo), (hi, lo), (mid, mid), (lo, hi), (hi, hi)],
        6: [(lo, lo), (hi, lo), (lo, mid), (hi, mid), (lo, hi), (hi, hi)],
    }[face]
    r = 34
    for x, y in spots:
        d.ellipse(((x - r) * k, (y - r) * k, (x + r) * k, (y + r) * k), fill=(70, 40, 0, 255))
    return img


def draw_logo(S):
    """Rounded dark tile, warm glow, big chilli, two gold dice tumbling past it."""
    W = S * 2  # supersample
    tile = Image.new("RGBA", (W, W), (0, 0, 0, 0))

    grad = Image.new("RGBA", (W, W))
    gd = ImageDraw.Draw(grad)
    for y in range(W):
        t = y / W
        gd.line([(0, y), (W, y)], fill=(int(36 - 18 * t), int(26 - 13 * t), int(28 - 14 * t), 255))
    glow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((W * 0.18, W * 0.22, W * 0.86, W * 0.90), fill=(255, 90, 30, 120))
    grad.alpha_composite(glow.filter(ImageFilter.GaussianBlur(W * 0.12)))

    mask = Image.new("L", (W, W), 0)
    r = int(W * 0.2)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, W - 1, W - 1), radius=r, fill=255)
    tile.paste(grad, (0, 0), mask)

    def place(img, x, y, shadow=0.5):
        sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
        sh.putalpha(img.getchannel("A").point(lambda a: int(a * shadow)))
        sh = sh.filter(ImageFilter.GaussianBlur(W * 0.015))
        tile.alpha_composite(sh, (x + int(W * 0.015), y + int(W * 0.025)))
        tile.alpha_composite(img, (x, y))

    # a die behind the chilli, bottom left
    ds = int(W * 0.34)
    back = draw_die(ds, 5).rotate(-22, resample=Image.BICUBIC, expand=True)
    place(back, int(W * 0.05), int(W * 0.52))

    cs = int(W * 0.86)
    ox, oy = int(W * 0.03), int(W * 0.10)
    place(draw_chilli(cs), ox, oy, 0.55)

    # the big one, top right, in front
    fs = int(W * 0.40)
    front = draw_die(fs, 6).rotate(16, resample=Image.BICUBIC, expand=True)
    place(front, int(W * 0.55), int(W * 0.02))

    border = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    bw = max(2, int(W * 0.012))
    ImageDraw.Draw(border).rounded_rectangle((bw, bw, W - 1 - bw, W - 1 - bw), radius=r - bw, outline=(255, 140, 60, 110), width=bw)
    tile.alpha_composite(border)
    # keep everything inside the tile
    tile.putalpha(Image.composite(tile.getchannel("A"), Image.new("L", (W, W), 0), mask))
    return tile.resize((S, S), Image.LANCZOS)


if __name__ == "__main__":
    (ROOT / "docs").mkdir(exist_ok=True)
    logo = draw_logo(1024)
    logo.save(ROOT / "docs" / "logo.png")
    logo.resize((400, 400), Image.LANCZOS).save(ROOT / "docs" / "logo-400.png")
    logo.resize((64, 64), Image.LANCZOS).save(ROOT / "SpicyLootRolls" / "Media" / "Logo.tga")
    print("wrote docs/logo.png, docs/logo-400.png, SpicyLootRolls/Media/Logo.tga")
