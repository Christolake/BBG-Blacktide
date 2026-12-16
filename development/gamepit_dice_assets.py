#!/usr/bin/env python3
"""The Game Pit's dice and coin (GamePitUI.lua), drawn at 512 px, saved at 128.

Blank bone dice: the number is a font string the addon draws on the face, so
one picture serves every result while the die tumbles. Shapes: coin, d4, d6,
d8, d10, d12, d20 - each seen from the front, light from the top left, the
face that carries the number the brightest. The same style as dice_assets.py.

Run from the checkout: python development/gamepit_dice_assets.py [preview.png]
"""
from math import cos, sin, pi
from pathlib import Path
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUTDIR = ROOT / "Media" / "games"
BIG, OUT = 512, 128
BONE = ((238, 226, 198), (92, 72, 52))      # lit, shadow
GOLD = ((255, 214, 92), (122, 78, 12))


def pt(p):
    return (p[0] * BIG / 64, p[1] * BIG / 64)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def solid(faces, material=BONE):
    """faces: [(points on the 64 grid, light 0..1)]"""
    lit, dark = material
    img = Image.new("RGBA", (BIG, BIG))
    d = ImageDraw.Draw(img)
    for pts, light in faces:
        d.polygon([pt(p) for p in pts], fill=mix(dark, lit, light) + (255,))
    for pts, light in faces:   # the edges: a bright line, light from the top left
        ps = [pt(p) for p in pts]
        for i in range(len(ps)):
            d.line([ps[i], ps[(i + 1) % len(ps)]], fill=mix(dark, (255, 250, 236), .75) + (255,), width=5)
    sheen = Image.new("L", (BIG, BIG), 0)
    ImageDraw.Draw(sheen).ellipse([BIG * .16, BIG * .04, BIG * .62, BIG * .46], fill=46)
    sheen = sheen.filter(ImageFilter.GaussianBlur(BIG * .06))
    white = Image.new("RGBA", (BIG, BIG), (255, 255, 255, 255))
    mask = Image.composite(sheen, Image.new("L", (BIG, BIG), 0), img.split()[3])
    img = Image.composite(white, img, mask.point(lambda v: v))
    return img


def ring(cx, cy, r, n, start):
    return [(cx + r * cos(start + 2 * pi * i / n), cy + r * sin(start + 2 * pi * i / n)) for i in range(n)]


def d4():
    T, L, R, C = (32, 3), (3, 58), (61, 58), (32, 41)
    return solid([((T, L, C), .70), ((T, R, C), .48), ((L, R, C), 1.0)])


def d6():
    o = [(4, 4), (60, 4), (60, 60), (4, 60)]
    i = [(13, 13), (51, 13), (51, 51), (13, 51)]
    return solid([((o[0], o[1], i[1], i[0]), .86), ((o[0], i[0], i[3], o[3]), .70),
                  ((o[1], o[2], i[2], i[1]), .42), ((o[3], i[3], i[2], o[2]), .34), (tuple(i), 1.0)])


def d8():
    T, R, B, L = (32, 2), (61, 33), (32, 62), (3, 33)
    A, P, Q = (32, 11), (52, 45), (12, 45)
    return solid([((L, T, A, Q), .72), ((T, R, P, A), .48), ((L, Q, P, R, B), .34), ((A, P, Q), 1.0)])


def d10():
    T, R, Bt, L = (32, 2), (61, 30), (32, 62), (3, 30)
    A, B, C, D = (32, 11), (50, 30), (32, 52), (14, 30)
    return solid([((T, R, B, A), .52), ((T, A, D, L), .76), ((L, D, C, Bt), .48), ((R, Bt, C, B), .34),
                  ((A, B, C, D), 1.0)])


def d12():
    cx, cy = 32, 33
    outer = ring(cx, cy, 30, 10, -pi / 2)
    inner = ring(cx, cy, 15, 5, -pi / 2)
    faces = []
    for k in range(5):
        a, b = inner[k], inner[(k + 1) % 5]
        o0, o1, o2 = outer[2 * k], outer[2 * k + 1], outer[(2 * k + 2) % 10]
        ang = -pi / 2 + 2 * pi * (k + .5) / 5
        light = .36 + .5 * max(0, -cos(ang + pi / 4))     # lit from the top left
        faces.append(((a, o0, o1, o2, b), light))
    faces.append((tuple(inner), 1.0))
    return solid(faces)


def d20():
    T, UR, R, B, L, UL = (32, 3), (57, 15), (60, 38), (31, 61), (4, 38), (7, 15)
    A, C, D = (18, 22), (46, 22), (31, 48)
    return solid([((T, A, C), .86), ((A, C, D), 1.0), ((T, UL, A), .72), ((T, UR, C), .56), ((UL, L, A), .52),
                  ((UR, R, C), .36), ((A, L, D), .64), ((C, R, D), .42), ((L, B, D), .48), ((R, B, D), .30)])


def coin():
    lit, dark = GOLD
    img = Image.new("RGBA", (BIG, BIG))
    d = ImageDraw.Draw(img)
    c, r = BIG / 2, BIG * .46
    d.ellipse([c - r, c - r, c + r, c + r], fill=mix(dark, lit, .45) + (255,))
    r2 = r * .84
    d.ellipse([c - r2, c - r2, c + r2, c + r2], fill=mix(dark, lit, .9) + (255,))
    r3 = r * .74
    d.ellipse([c - r3, c - r3, c + r3, c + r3], outline=mix(dark, lit, .55) + (255,), width=6)
    for k in range(40):   # the milled rim
        a = 2 * pi * k / 40
        d.line([(c + r * .87 * cos(a), c + r * .87 * sin(a)), (c + r * .98 * cos(a), c + r * .98 * sin(a))],
               fill=mix(dark, lit, .25) + (255,), width=4)
    sheen = Image.new("L", (BIG, BIG), 0)
    ImageDraw.Draw(sheen).ellipse([BIG * .16, BIG * .08, BIG * .6, BIG * .44], fill=70)
    sheen = sheen.filter(ImageFilter.GaussianBlur(BIG * .05))
    mask = Image.composite(sheen, Image.new("L", (BIG, BIG), 0), img.split()[3])
    return Image.composite(Image.new("RGBA", (BIG, BIG), (255, 255, 255, 255)), img, mask)


def deadhand_icon():
    """Dead Man's Hand's button icon: two cards fanned, the Tank and the DPS"""
    from PIL import ImageFont
    size = BIG
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    bg = Image.new("RGBA", (size, size))
    d = ImageDraw.Draw(bg)
    for y in range(size):          # the guild's red, darker at the foot
        k = y / size
        d.line([(0, y), (size, y)], fill=(int(96 - 50 * k), int(16 - 8 * k), int(18 - 8 * k), 255))
    d.rectangle([0, 0, size - 1, size - 1], outline=(40, 26, 20, 255), width=14)
    img.alpha_composite(bg)

    def card(role, angle, dx):
        w, h = int(size * .46), int(size * .64)
        c = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        cd = ImageDraw.Draw(c)
        cd.rounded_rectangle([0, 0, w - 1, h - 1], radius=18, fill=(77, 56, 41, 255))
        cd.rounded_rectangle([7, 7, w - 8, h - 8], radius=14, fill=(219, 204, 173, 255))
        icon = Image.open(ROOT / "Media" / "roles" / (role + ".tga")).convert("RGBA").resize((int(w * .72), int(w * .72)), Image.LANCZOS)
        c.alpha_composite(icon, ((w - icon.width) // 2, (h - icon.height) // 2 + 10))
        c = c.rotate(angle, resample=Image.BICUBIC, expand=True)
        img.alpha_composite(c, ((size - c.width) // 2 + dx, (size - c.height) // 2))

    card("dps", 14, -60)
    card("tank", -10, 55)
    return img


DICE = {"coin": coin, "d4": d4, "d6": d6, "d8": d8, "d10": d10, "d12": d12, "d20": d20}


def main():
    OUTDIR.mkdir(parents=True, exist_ok=True)
    pics = {}
    for name, fn in DICE.items():
        img = fn().resize((OUT, OUT), Image.LANCZOS)
        img.save(OUTDIR / f"{name}.tga", compression=None)
        pics[name] = img
    deadhand_icon().resize((64, 64), Image.LANCZOS).save(OUTDIR / "deadhand.tga", compression=None)
    # a plain white dot (tinted in the game: rounds and games won, lost, in play)
    dot = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    ImageDraw.Draw(dot).ellipse([24, 24, 232, 232], fill=(255, 255, 255, 255))
    dot.resize((32, 32), Image.LANCZOS).save(OUTDIR / "dot.tga", compression=None)
    if len(sys.argv) > 1:
        sheet = Image.new("RGBA", (OUT * len(pics) + 20, OUT + 20), (24, 18, 18, 255))
        for i, img in enumerate(pics.values()):
            sheet.alpha_composite(img, (10 + i * OUT, 10))
        sheet.save(sys.argv[1])


if __name__ == "__main__":
    main()
