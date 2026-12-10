"""Build native Console icons from the approved Blacktide artwork.

The original developer-supplied artwork is retained as reference. The
transparent master is used directly in all native icon formats.
"""
from pathlib import Path
import argparse
from PIL import Image

ARTWORK = Path(__file__).resolve().with_name("blacktide-console-art.png")
ICO_SIZES = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]


def make_icon(out):
    out.mkdir(parents=True, exist_ok=True)
    with Image.open(ARTWORK) as source:
        if source.size != (1024, 1024) or source.mode != "RGBA":
            raise ValueError("Console artwork must be 1024 x 1024 RGBA")
        img = source.copy()
    alpha = img.getchannel("A").point(lambda a: 255 if a >= 245 else a)
    img.putalpha(alpha)
    if alpha.getextrema() != (0, 255) or any(alpha.getpixel(p) != 0 for p in ((0, 0), (1023, 0), (0, 1023), (1023, 1023))):
        raise ValueError("Console icon requires a transparent exterior and opaque artwork")
    # Preserve the alpha channel at every native icon size.
    img.resize((256, 256), Image.Resampling.LANCZOS).save(out / "blacktide-console.png")
    img.save(out / "blacktide-console.ico", sizes=ICO_SIZES)
    img.save(out / "blacktide-console.icns")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("output", type=Path)
    make_icon(p.parse_args().output)
