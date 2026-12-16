#!/usr/bin/env python3
"""Build the extra role icons and the Spoils team crest from approved art.

Role icons (Media/roles and Media/roles/minimal, 64 px like the others):
  ranged     a bow and arrow in the red DPS style (the sword stays "melee")
  dps_tank   the hybrid minus its wings: amber shield + sword
  dps_heal   the hybrid minus its shield: sword + wings
  tank_heal  the hybrid minus its sword: amber shield + wings
The illustrated set is cut from Art/roles/role-icons-compact-proposal.png:
the sword and wings come straight out of the hybrid, the whole shield is the
tank shield recoloured to the hybrid's amber (the hybrid's own shield is
hidden behind the sword). The minimal set reuses the minimal hybrid's parts.

Team crest (Media/spoils, 128 px), drawn in game as three layers so any team
colour works: team_base (field and kraken), team_rim (the shield's border in
grey, tinted with the team colour) and team_outline (a thin ring around it,
for dark teams such as Black).

Run from the checkout: python development/role_variant_assets.py
Needs Pillow, numpy, scipy and opencv-python-headless.
"""
from pathlib import Path
import math

import cv2
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter
from scipy.ndimage import binary_dilation, binary_fill_holes, label, find_objects

ROOT = Path(__file__).resolve().parent.parent
SHEET = ROOT / "Art/roles/role-icons-compact-proposal.png"
CREAM = (226, 216, 195)
OUTLINE = (28, 22, 20)


def components(alpha, count):
    lab, n = label(alpha)
    areas = np.bincount(lab.ravel())
    areas[0] = 0
    ids = sorted(range(1, n + 1), key=lambda i: areas[i], reverse=True)[:count]
    bounds = find_objects(lab)
    ids.sort(key=lambda i: bounds[i - 1][1].start)
    return lab, ids, bounds


def poly(size, pts):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).polygon(pts, fill=255)
    return np.array(m) > 0


def outline(img, px, color=OUTLINE):
    alpha = img[:, :, 3] > 40
    ring = binary_dilation(alpha, iterations=px) & ~alpha
    out = img.copy()
    out[ring] = list(color) + [245]
    return out


def to_icon(image, size=64, art=60):
    image = image.crop(image.getbbox())
    factor = art / max(image.size)
    image = image.resize((max(1, round(image.width * factor)), max(1, round(image.height * factor))),
                         Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (size, size))
    canvas.paste(image, ((size - image.width) // 2, (size - image.height) // 2))
    return canvas


def illustrated():
    sheet = np.array(Image.open(SHEET).convert("RGBA"))
    lab, ids, bounds = components(sheet[:, :, 3] > 30, 4)
    crops = []
    for i in ids:
        ys, xs = bounds[i - 1]
        crops.append((ys.start, ys.stop, xs.start, xs.stop))
    y0, y1, x0, x1 = crops[3]
    hyb = sheet[y0 - 6:y1 + 6, x0 - 6:x1 + 6].copy()
    H, W = hyb.shape[:2]
    si = hyb.astype(int)
    r, g, b, a = (si[:, :, i] for i in range(4))
    yy = np.mgrid[0:H, 0:W][0]
    orange = (r > 120) & (b < 45) & (r - b > 90)
    # wings: the warm, light feathers left and right of the sword
    pommel = poly((W, H), [(194, 0), (324, 0), (324, 62), (312, 70), (206, 70), (194, 62)])
    grip = poly((W, H), [(209, 60), (307, 60), (307, 219), (209, 219)])
    guard = poly((W, H), [(142, 217), (374, 217), (390, 233), (390, 316), (376, 330), (312, 330),
                          (300, 346), (216, 346), (204, 330), (140, 330), (126, 316), (126, 233)])
    blade = poly((W, H), [(204, 330), (312, 330), (290, 600), (258, 686), (226, 600)])
    sword = pommel | grip | guard | blade
    feather = (b >= 45) & (r - b >= 22) & (r >= 110) & (a > 100) & ~sword & (yy >= 185) & (yy < 405)
    flab, n = label(feather)
    areas = np.bincount(flab.ravel())
    areas[0] = 0
    wing = np.isin(flab, [i for i in range(1, n + 1) if areas[i] > 400])
    wing = binary_fill_holes(binary_dilation(wing, iterations=2))
    lum = (r + g + b) / 3
    wing |= binary_dilation(wing, iterations=7) & ~wing & (lum < 75) & (b > 8) & ~sword
    sword_px = sword & ~(orange & ~grip) & ~wing

    def layer(mask):
        out = np.zeros_like(hyb)
        out[mask] = hyb[mask]
        return out

    wings = Image.fromarray(outline(layer(wing), 4))
    sword_img = Image.fromarray(outline(layer(sword_px), 5))
    # the tank shield, blue panels turned to the hybrid's amber
    y0, y1, x0, x1 = crops[0]
    tank = sheet[y0 - 6:y1 + 6, x0 - 6:x1 + 6].copy()
    tlab, tids, _ = components(tank[:, :, 3] > 20, 1)
    tank[tlab != tids[0]] = 0
    hsv = cv2.cvtColor(np.ascontiguousarray(tank[:, :, :3]), cv2.COLOR_RGB2HSV).astype(int)
    tr, tg, tb = (tank[:, :, i].astype(int) for i in range(3))
    blue = (tb > tr + 40) & (tb > tg + 20)
    hsv[blue, 0] = 19
    hsv[blue, 1] = np.clip(hsv[blue, 1] * 1.05 + 30, 0, 255)
    hsv[blue, 2] = np.clip(hsv[blue, 2] * 1.15 + 25, 0, 255)
    rgb = cv2.cvtColor(hsv.astype(np.uint8), cv2.COLOR_HSV2RGB)
    tank[:, :, :3] = np.where(blue[:, :, None], rgb, tank[:, :, :3])
    shield = Image.fromarray(tank)
    shield = shield.crop(shield.getbbox())

    def sized(width):
        return shield.resize((width, int(width * shield.height / shield.width)), Image.Resampling.LANCZOS)

    C = 760  # canvas large enough for the spread wings
    def canvas(parts):
        c = Image.new("RGBA", (C, C))
        for part, pos in parts:
            c.alpha_composite(part, pos)
        return c

    off = ((C - W) // 2, (C - H) // 2)
    big = sized(430)
    dps_tank = canvas([(big, (C // 2 - big.width // 2, off[1] + H - big.height - 8)), (sword_img, off)])
    dps_heal = canvas([(wings, off), (sword_img, off)])
    small = sized(370)
    spread = wings.crop((0, 150, W, 440))
    spread = spread.resize((int(W * 1.12), int(290 * 1.12)), Image.Resampling.LANCZOS)
    sy = off[1] + H - small.height - 8
    tank_heal = canvas([(spread, (C // 2 - spread.width // 2, sy + 40)), (small, (C // 2 - small.width // 2, sy))])
    y0, y1, x0, x1 = crops[1]
    return {"dps_tank": dps_tank, "dps_heal": dps_heal, "tank_heal": tank_heal,
            "ranged": bow(Image.fromarray(np.ascontiguousarray(sheet[y0:y1, x0:x1])), Image.fromarray(hyb))}


def bow(dps, hyb, flat=None):
    """A bow and arrow pointing up and right like the DPS sword."""
    N = 700

    def tile(patch):
        row = Image.new("RGBA", (patch.width * 2, patch.height))
        row.paste(patch, (0, 0))
        row.paste(patch.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (patch.width, 0))
        block = Image.new("RGBA", (row.width, row.height * 2))
        block.paste(row, (0, 0))
        block.paste(row.transpose(Image.Transpose.FLIP_TOP_BOTTOM), (0, row.height))
        out = Image.new("RGBA", (N, N))
        for x in range(0, N, block.width):
            for y in range(0, N, block.height):
                out.paste(block, (x, y))
        return out

    if flat:
        red = metal = Image.new("RGBA", (N, N), flat + (255,))
    else:
        red = tile(dps.crop((300, 235, 350, 285)).resize((100, 100), Image.Resampling.LANCZOS))
        metal = tile(dps.crop((330, 60, 380, 90)).resize((100, 60), Image.Resampling.LANCZOS))
        metal = Image.merge("RGBA", [c.point(lambda v: int(v * 0.74)) for c in metal.split()[:3]]
                            + [metal.split()[3]])

    def mask(fn):
        m = Image.new("L", (N, N), 0)
        fn(ImageDraw.Draw(m))
        return m

    cx, cy, R = 430, 350, 300

    def arc(off):
        pts = []
        for i in range(101):
            t = i / 100
            ang = math.radians(-62 + 124 * t)
            w = off * (1 - 0.55 * abs(2 * t - 1) ** 1.3)
            pts.append((cx - R + R * math.cos(ang) + w * math.cos(ang), cy + R * math.sin(ang) + w * math.sin(ang)))
        return pts

    def band(width):
        a, b = arc(width / 2), arc(-width / 2)
        return mask(lambda d: d.polygon(a + b[::-1], fill=255))

    tips = [arc(0)[0], arc(0)[-1]]
    img = Image.new("RGBA", (N, N))
    string = (CREAM if flat else (232, 221, 196)) + (255,)
    img.paste(Image.new("RGBA", (N, N), string), (0, 0), mask(lambda d: d.line(tips, fill=255, width=11 if not flat else 16)))
    y0 = cy
    img.paste(metal, (0, 0), mask(lambda d: d.rectangle([120, y0 - 14, 540, y0 + 14], fill=255)))
    if not flat:
        img.paste(Image.new("RGBA", (N, N), (238, 232, 222, 255)), (0, 0),
                  mask(lambda d: d.rectangle([120, y0 - 12, 540, y0 - 6], fill=255)))

    def fletching(d):
        for s in (-1, 1):
            d.polygon([(115, y0), (215, y0), (165, y0 + s * 62), (80, y0 + s * 66)], fill=255)

    img.paste(red, (0, 0), mask(fletching))
    img.paste(metal, (0, 0), band(84))
    if not flat:
        img.paste(red, (0, 0), band(44))
    for x, y in tips:
        img.paste(metal, (0, 0), mask(lambda d: d.ellipse([x - 26, y - 26, x + 26, y + 26], fill=255)))
    if not flat:
        grip = hyb.crop((212, 82, 302, 206)).resize((92, 130), Image.Resampling.LANCZOS)
        img.alpha_composite(grip, (int(cx - 46), cy - 65))
    img.paste(metal, (0, 0), mask(lambda d: d.polygon(
        [(520, y0 - 46), (560, y0 - 46), (655, y0), (560, y0 + 46), (520, y0 + 46), (540, y0)], fill=255)))
    if not flat:
        img.paste(red, (0, 0), mask(lambda d: d.polygon(
            [(548, y0 - 24), (568, y0 - 24), (622, y0), (568, y0 + 24), (548, y0 + 24), (560, y0)], fill=255)))
        alpha = img.getchannel("A").point(lambda v: 255 if v > 40 else 0)
        out = Image.new("RGBA", (N, N))
        out.paste(Image.new("RGBA", (N, N), OUTLINE + (245,)), (0, 0), alpha.filter(ImageFilter.MaxFilter(17)))
        out.alpha_composite(img)
        img = out
    return img.rotate(45, resample=Image.Resampling.BICUBIC, expand=True)


def minimal():
    hyb = np.array(Image.open(ROOT / "Media/roles/minimal/hybrid.tga").convert("RGBA"))
    tank = Image.open(ROOT / "Media/roles/minimal/tank.tga").convert("RGBA")
    lab, ids, _ = components(hyb[:, :, 3] > 60, 4)
    # ids by x: left wing, sword, U shield, right wing (the sword starts at x 21, the U at 10)
    parts = {}
    for i in ids:
        ys, xs = np.nonzero(lab == i)
        parts[(xs.min(), xs.max())] = i
    order = sorted(parts)
    left, right = parts[order[0]], parts[order[-1]]
    middle = [parts[k] for k in order[1:-1]]
    # the U is the lower one
    def lowest(i):
        return np.nonzero(lab == i)[0].max()
    u = max(middle, key=lowest)
    sword = min(middle, key=lowest)
    near = binary_dilation(np.isin(lab, ids), iterations=1)

    def keep(*labels):
        m = binary_dilation(np.isin(lab, labels), iterations=1) & near
        out = np.zeros_like(hyb)
        out[m] = hyb[m]
        return Image.fromarray(out)

    up = 8
    big = 512
    out = {"dps_tank": keep(sword, u), "dps_heal": keep(sword, left, right)}
    wings = keep(left, right).resize((big, big), Image.Resampling.LANCZOS)
    t = tank.crop(tank.getbbox())
    t = t.resize((int(big * 0.62), int(big * 0.62 * t.height / t.width)), Image.Resampling.LANCZOS)
    th = Image.new("RGBA", (big, big))
    th.alpha_composite(wings, (0, up * 8))
    th.alpha_composite(t, ((big - t.width) // 2, big - t.height - 8))
    out["tank_heal"] = th
    out["ranged"] = bow(None, None, flat=CREAM)
    return out


def crest():
    icon = np.array(Image.open(ROOT / "Media/BlacktideIcon.tga").convert("RGBA")).astype(float)
    r, g, b, a = (icon[:, :, i] for i in range(4))
    rim = np.clip((r - np.maximum(g, b) - 30) / 100, 0, 1)
    base = icon.copy()
    base[:, :, 3] = a * (1 - rim)
    shade = np.clip(r / 180 * 235, 0, 255)
    tint = np.zeros_like(icon)
    tint[:, :, 0] = tint[:, :, 1] = tint[:, :, 2] = shade
    tint[:, :, 3] = a * rim
    solid = a > 40
    ring = binary_dilation(solid, iterations=3) & ~solid
    edge = np.zeros_like(icon)
    edge[ring] = [255, 255, 255, 235]
    return {name: Image.fromarray(img.astype(np.uint8)) for name, img in
            (("team_base", base), ("team_rim", tint), ("team_outline", edge))}


def main():
    for name, image in illustrated().items():
        to_icon(image).save(ROOT / f"Media/roles/{name}.tga")
        image.crop(image.getbbox()).save(ROOT / f"Art/roles/{name}.png")
    for name, image in minimal().items():
        to_icon(image).save(ROOT / f"Media/roles/minimal/{name}.tga")
    for name, image in crest().items():
        image.save(ROOT / f"Media/spoils/{name}.tga")
    print("role variants and team crest written")


if __name__ == "__main__":
    main()
