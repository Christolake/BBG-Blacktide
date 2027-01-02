#!/usr/bin/env python3
"""Export Tank and DPS from the original sheet. See role_marks.html for Healer and Hybrid.

The icons must stay distinct at the 16px roster size. Keep their assigned
colors fixed, isolate each alpha silhouette, and preserve its proportions.
"""
from pathlib import Path
import argparse

import numpy as np
from PIL import Image
from scipy.ndimage import label, find_objects, distance_transform_edt

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "Art/roles/role-icons-compact-proposal.png"
NAMES = ("tank", "dps", "heal", "hybrid")
SIZE = 64
ART_SIZE = 60


def build(source):
    pixels = np.array(Image.open(source).convert("RGBA"))
    alpha = pixels[:, :, 3]
    labels, count = label(alpha > 30)
    areas = np.bincount(labels.ravel())
    ids = sorted(range(1, count + 1), key=lambda i: areas[i], reverse=True)[:4]
    bounds = find_objects(labels)
    if len(ids) != 4 or min(areas[i] for i in ids) < 0.05 * alpha.size:
        raise ValueError("Expected four large independent role silhouettes")
    ids.sort(key=lambda i: bounds[i - 1][1].start)
    # Preserve subpixel antialiasing only immediately outside each silhouette,
    # assigning overlapping bounding boxes to the nearest opaque component.
    distances, nearest = distance_transform_edt(~np.isin(labels, ids), return_indices=True)
    owners = labels[tuple(nearest)]
    for name, component in zip(NAMES, ids):
        keep = (owners == component) & (distances <= 3) & (alpha > 0)
        y, x = np.where(keep)
        crop = pixels[y.min():y.max() + 1, x.min():x.max() + 1].copy()
        crop[~keep[y.min():y.max() + 1, x.min():x.max() + 1]] = 0
        icon = Image.fromarray(crop, "RGBA")
        factor = ART_SIZE / max(icon.size)
        icon = icon.resize(tuple(round(s * factor) for s in icon.size), Image.Resampling.LANCZOS)
        canvas = Image.new("RGBA", (SIZE, SIZE))
        canvas.paste(icon, ((SIZE - icon.width) // 2, (SIZE - icon.height) // 2))
        if name in ("tank", "dps"):
            validate(name, canvas)
        yield name, canvas


def validate(name, image):
    assert image.size == (SIZE, SIZE) and image.mode == "RGBA"
    x0, y0, x1, y1 = image.getbbox()
    assert min(x0, y0, SIZE - x1, SIZE - y1) >= 2
    # Count recognizable role-colored pixels after downscaling to roster size.
    miniature = np.array(image.resize((16, 16), Image.Resampling.LANCZOS)).astype(int)
    r, g, b, a = miniature.transpose(2, 0, 1)
    colors = {
        "tank": (b > r + 30) & (b > g + 20),
        "dps": (r > g + 45) & (r > b + 45),
        "heal": (g > r + 35) & (g > b + 35),
        "hybrid": (r > b + 60) & (g > b + 35) & (r > 140),
    }
    colored = int(np.count_nonzero(colors[name] & (a > 160)))
    assert colored >= 12, f"{name}: role color too small at 16px ({colored})"
    print(f"{name}: 16px role-color coverage {colored} pixels")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, default=SOURCE)
    parser.add_argument("--output", type=Path, default=ROOT / "Media/roles")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    for name, image in build(args.source):
        path = args.output / f"{name}.tga"
        if name in ("heal", "hybrid"):
            if args.check:
                validate(name, Image.open(path))
                minimal = Image.open(args.output / "minimal" / path.name)
                assert minimal.mode == "RGBA" and minimal.size == (SIZE, SIZE) and minimal.getbbox()
            continue
        if args.check:
            actual = Image.open(path)
            assert actual.mode == "RGBA" and actual.size == image.size
            assert actual.tobytes() == image.tobytes(), f"{path} is out of date"
        else:
            image.save(path, compression=None)


if __name__ == "__main__":
    main()
