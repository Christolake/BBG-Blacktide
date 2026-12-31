"""Render original small gold line symbols for the victory banner."""
from pathlib import Path
from PIL import Image, ImageDraw

def render(name):
    image = Image.new("RGBA", (256, 256), (246, 209, 133, 0))
    pen = ImageDraw.Draw(image)
    ink = (246, 209, 133, 255)
    if name == "Clock":
        pen.ellipse((14, 14, 242, 242), outline=ink, width=22)
        pen.line([(128, 60), (128, 128), (176, 158)], fill=ink, width=21, joint="curve")
    else:
        pen.ellipse((142, 46, 213, 117), outline=ink, width=20)
        pen.arc((106, 137, 250, 294), 275, 360, fill=ink, width=21)
        pen.ellipse((48, 26, 134, 112), outline=ink, width=21)
        pen.arc((6, 131, 176, 310), 180, 360, fill=ink, width=22)
    image.resize((64, 64), Image.Resampling.LANCZOS).save(
        Path(__file__).resolve().parents[1] / "Media" / ("boss" + name + ".tga"))

if __name__ == "__main__":
    for kind in ("Clock", "Group"):
        render(kind)
