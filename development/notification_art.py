#!/usr/bin/env python3
"""Compose fixed semantic bounty badges from our approved layered Campfire art."""
from pathlib import Path
from PIL import Image, ImageDraw
import numpy as np

root = Path(__file__).resolve().parents[1]
media = root / "Media"
out = media / "alerts"
out.mkdir(exist_ok=True)
base = Image.open(media / "campfire/bountyBoard.tga").convert("RGBA")
fill = Image.open(media / "campfire/bountyBoardFill.tga").convert("RGBA")
tint = np.array(fill)
tint[:, :, :3] = (tint[:, :, :3].astype(float) * np.array([.72, .54, .39])).astype(np.uint8)
master = Image.alpha_composite(base, Image.fromarray(tint, "RGBA"))
# Thick distinguishable X/check on a small dark iron token. Semantic colors
# aren't guild colors; a claim icon never signifies cryptographic verification.
for name, color, shape in (
    ("bountyPosted", (206, 102, 82), [(178,181),(218,220),(198,201),(218,181),(178,220)]),
    ("bountyClaimed", (155, 197, 121), [(176,201),(192,216),(223,181)]),
):
    canvas = master.copy()
    overlay = Image.new("RGBA", (512,512))
    d = ImageDraw.Draw(overlay)
    d.ellipse((318,318,486,486),fill=(20,17,15,248),outline=(154,117,74,255),width=7)
    if name=="bountyPosted":
        strokes = [shape[:2],shape[3:]]
    else:
        strokes = [shape]
    for pts in strokes:
        coords=[(x*2,y*2) for x,y in pts]
        d.line(coords,fill=(8,6,5,255),width=21,joint="curve")
        d.line(coords,fill=(*color,255),width=13,joint="curve")
    canvas = Image.alpha_composite(canvas, overlay.resize((256,256),Image.Resampling.LANCZOS))
    canvas.save(out / (name + ".tga"))
