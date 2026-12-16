#!/usr/bin/env python3
"""The eight d20 dice of DiceRolls.lua, drawn at 256 px (they show at 120).

The same design as the first 64 px pixel art (an icosahedron seen from above,
ten faces, light from the top left, bright edges), drawn as vectors at 1024 px
and scaled down, so the edges stay sharp when the die fills the screen.
Each material is one colour; the faces are that colour lit at their angle.
Heritage (platinum) is a clear ice blue, apart from common white marble.

Run from the checkout: python development/dice_assets.py
"""
from pathlib import Path
import random

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
BIG, OUT = 1024, 256

# the outline and inner points, on the original 64 px grid
T, UR, R, B, L, UL = (32, 3), (57, 15), (60, 38), (31, 61), (4, 38), (7, 15)
A, C, D = (18, 22), (46, 22), (31, 48)          # the centre face's corners
FACES = [  # (points, light)
    ((T, A, C), 0.86), ((A, C, D), 1.00), ((T, UL, A), 0.72), ((T, UR, C), 0.56),
    ((UL, L, A), 0.52), ((UR, R, C), 0.36), ((A, L, D), 0.64), ((C, R, D), 0.42),
    ((L, B, D), 0.48), ((R, B, D), 0.30),
]
EDGES = [(T, A), (T, C), (A, C), (A, D), (C, D), (A, UL), (A, L), (C, UR), (C, R), (L, D), (R, D), (D, B),
         (T, UL), (UL, L), (L, B), (B, R), (R, UR), (UR, T)]

MATERIALS = {   # base colour (lit face), shadow tint
    "iron": ((150, 152, 158), (40, 42, 48)),
    "marble": ((246, 244, 238), (120, 118, 116)),
    "jade": ((70, 214, 120), (8, 70, 34)),
    "sapphire": ((70, 140, 255), (10, 34, 100)),
    "amethyst": ((196, 104, 255), (52, 14, 96)),
    "amber": ((255, 152, 40), (110, 44, 6)),
    "gold": ((255, 214, 72), (124, 82, 10)),
    "platinum": ((120, 224, 255), (16, 92, 140)),   # heritage: ice blue, not white
}


def pt(p):
    return (p[0] * BIG / 64, p[1] * BIG / 64)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def die(name):
    lit, dark = MATERIALS[name]
    img = Image.new("RGBA", (BIG, BIG))
    d = ImageDraw.Draw(img)
    for pts, light in FACES:
        d.polygon([pt(p) for p in pts], fill=mix(dark, lit, light) + (255,))
    # a soft sheen across the top: light from the top left
    sheen = Image.new("L", (BIG, BIG), 0)
    ImageDraw.Draw(sheen).ellipse([BIG * .18, BIG * .02, BIG * .66, BIG * .5], fill=70)
    sheen = sheen.filter(ImageFilter.GaussianBlur(BIG * .06))
    white = Image.new("RGBA", (BIG, BIG), (255, 255, 255, 0))
    white.putalpha(sheen)
    mask = img.getchannel("A")
    img = Image.alpha_composite(img, Image.composite(white, Image.new("RGBA", (BIG, BIG)), mask))
    # marble: a few soft grey veins
    if name == "marble":
        rnd = random.Random(7)
        veins = Image.new("RGBA", (BIG, BIG))
        vd = ImageDraw.Draw(veins)
        for _ in range(3):
            x, y = rnd.uniform(.1, .9) * BIG, rnd.uniform(.1, .9) * BIG
            pts = [(x, y)]
            for _ in range(8):
                x += rnd.uniform(-60, 90); y += rnd.uniform(-30, 70)
                pts.append((x, y))
            vd.line(pts, fill=(170, 166, 160, 60), width=6, joint="curve")
        veins = veins.filter(ImageFilter.GaussianBlur(3))
        img = Image.alpha_composite(img, Image.composite(veins, Image.new("RGBA", (BIG, BIG)), mask))
    # bright edges, as in the pixel art, and a dark rim around the whole die
    edge = mix(lit, (255, 255, 255), .55) + (200,)
    d = ImageDraw.Draw(img)
    for a, b in EDGES:
        d.line([pt(a), pt(b)], fill=edge, width=14)
    rim = [pt(p) for p in (T, UR, R, B, L, UL, T)]
    d.line(rim, fill=mix(dark, (0, 0, 0), .5) + (255,), width=18, joint="curve")
    return img.resize((OUT, OUT), Image.Resampling.LANCZOS)


def main():
    for name in MATERIALS:
        die(name).save(ROOT / f"Media/dice/{name}.tga")
    print("dice written")


if __name__ == "__main__":
    main()
