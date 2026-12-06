"""Extract the eight approved Campfire masters, registered RGBA TGA layers.

The alpha components isolate individual silhouettes instead of cutting across
the irregular sheet gutters. Regions are authored on the original 1774x887
sheet; the same transform maps the art and its accent mask onto 256px canvases.
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from war_council_layers import split, tinted

# In sheet reading order, exact semantic accent areas. Chroma selection in
# these regions protects stitching, metal fittings, parchment and ivory.
REGIONS = {
    "bountyBoard": [
        [(112, 40), (174, 40), (175, 275), (106, 275)],
        [(334, 16), (425, 16), (425, 112), (350, 110)],
    ],
    "musters": [
        [(447, 12), (819, 12), (819, 105), (599, 113), (600, 345),
         (765, 345), (763, 419), (444, 418)],
        [(600, 220), (665, 225), (665, 290), (606, 287)],
        [(680, 180), (735, 170), (740, 227), (680, 228)],
        [(760, 119), (811, 117), (812, 180), (760, 180)],
    ],
    "topDonors": [
        [(1161, 144), (1280, 146), (1306, 409), (1191, 414), (1185, 240)],
    ],
    "gamePit": [
        [(1320, 249), (1420, 252), (1470, 339), (1615, 347), (1650, 278),
         (1758, 244), (1754, 428), (1317, 428)],
        [(1530, 63), (1689, 68), (1691, 230), (1547, 222)],
    ],
    "companyHonors": [
        [(119, 438), (313, 438), (313, 562), (119, 565)],
    ],
    "trainingGrounds": [
        [(450, 655), (570, 645), (630, 659), (610, 848), (452, 864), (425, 786)],
        [(531, 633), (729, 638), (748, 809), (689, 811), (668, 700), (531, 705)],
    ],
    "companyChronicles": [
        [(879, 487), (956, 472), (958, 747), (1042, 741), (1089, 745),
         (1104, 869), (987, 873), (972, 795), (879, 786)],
        [(979, 531), (1089, 531), (1089, 601), (979, 601)],
    ],
    "fieldContracts": [
        [(1387, 561), (1730, 524), (1744, 710), (1658, 733),
         (1575, 718), (1473, 697), (1374, 651)],
        [(1521, 460), (1647, 462), (1658, 554), (1517, 562)],
    ],
}


def extract(source):
    art = np.array(Image.open(source).convert("RGBA"))
    if art.shape[:2] != (887, 1774):
        raise ValueError("Expected approved 1774x887 Campfire sheet")
    labels, _ = ndimage.label(art[:, :, 3] > 12)
    counts = np.bincount(labels.ravel())
    counts[0] = 0
    components = np.argsort(counts)[-8:]
    boxes = ndimage.find_objects(labels)
    assert min(counts[components]) > 80000
    # Sort by row, then horizontally. The silhouette can straddle a cell.
    components = sorted(components, key=lambda i: (
        boxes[i - 1][0].start > 425, boxes[i - 1][1].start))
    for name, component in zip(REGIONS, components):
        y, x = boxes[component - 1]
        x0, y0 = max(0, x.start - 2), max(0, y.start - 2)
        x1, y1 = min(art.shape[1], x.stop + 2), min(art.shape[0], y.stop + 2)
        crop = art[y0:y1, x0:x1].copy()
        # Keep edge antialiasing, but reject detached low-alpha background noise.
        keep = ndimage.binary_dilation(labels[y0:y1, x0:x1] == component, iterations=1)
        crop[~keep] = 0
        crop[crop[:, :, 3] <= 3] = 0
        h, w = crop.shape[:2]
        scale = 218 / max(w, h)
        nw, nh = round(w * scale), round(h * scale)
        dx, dy = (256 - nw) // 2, (256 - nh) // 2
        master = Image.new("RGBA", (256, 256))
        master.paste(Image.fromarray(crop).resize((nw, nh), Image.Resampling.LANCZOS), (dx, dy))
        polygons = [[(round((px-x0)*nw/w+dx), round((py-y0)*nh/h+dy))
                     for px, py in poly] for poly in REGIONS[name]]
        base, fill = split(master, polygons)
        yield name, master, base, fill


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("source", type=Path)
    p.add_argument("output", type=Path)
    p.add_argument("--preview", type=Path)
    args = p.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    colors = [("ORIGINAL", None), ("SANGUINE", "a65c4e"),
              ("TIDESAGE", "48c7ad"), ("ARGENTUM", "d5f5ff")]
    preview = Image.new("RGB", (1024, 536 * len(colors)), "#252526")
    draw = ImageDraw.Draw(preview)
    for i, (name, master, base, fill) in enumerate(extract(args.source)):
        b, f, m = map(np.asarray, (base, fill, master))
        assert np.array_equal(f[:,:,0], f[:,:,1]) and np.array_equal(f[:,:,0], f[:,:,2])
        assert 100 < np.count_nonzero(f[:,:,3]) < np.count_nonzero(m[:,:,3])
        fixed = (f[:,:,3] == 0) & (m[:,:,3] > 0)
        assert np.array_equal(b[fixed], m[fixed])
        combined = np.asarray(Image.alpha_composite(base, fill))
        assert np.max(np.abs(combined[:,:,3].astype(int) - m[:,:,3])) <= 1
        base.save(args.output / (name + ".tga"))
        fill.save(args.output / (name + "Fill.tga"))
        for row, (label, color) in enumerate(colors):
            y = row * 536
            draw.text((8, y + 5), label, fill="#e9d4a3")
            im = tinted(base, fill, color) if color else master
            preview.paste(im, (i % 4 * 256, y + 24 + i // 4 * 256), im)
    if args.preview:
        preview.save(args.preview)


if __name__ == "__main__":
    main()
