"""Build native Console icons from the approved Blacktide artwork.

The source is the developer-supplied artwork, kept unchanged. Pillow is
build-time only; no downloaded graphics or generated substitutes are used.
"""
from pathlib import Path
import argparse
from PIL import Image

ARTWORK = Path(__file__).resolve().with_name("blacktide-console-art.jpg")
ICO_SIZES = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]


def make_icon(out):
    out.mkdir(parents=True, exist_ok=True)
    with Image.open(ARTWORK) as source:
        if source.size != (1024, 1024):
            raise ValueError("Console artwork must be 1024 x 1024")
        img = source.convert("RGBA")
    # Preserve the original black background, proportions and complete artwork.
    img.resize((256, 256), Image.Resampling.LANCZOS).save(out / "blacktide-console.png")
    img.save(out / "blacktide-console.ico", sizes=ICO_SIZES)
    img.save(out / "blacktide-console.icns")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("output", type=Path)
    make_icon(p.parse_args().output)
