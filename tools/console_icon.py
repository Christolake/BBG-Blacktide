"""Make Blacktide Console's native icons from its own Kraken insignia.

The black parchment, crimson trim and red quill are original vector-style
artwork. The Kraken is the existing addon mark. Pillow is build-time only.
"""
from pathlib import Path
import argparse
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
S = 2  # supersampling, 1024 px source for macOS high-DPI icons


def points(path):
    return [(round(x*S), round(y*S)) for x, y in path]


def make_icon(out):
    out.mkdir(parents=True, exist_ok=True)
    img = Image.new("RGBA", (512*S, 512*S))
    d = ImageDraw.Draw(img)

    def rounded(box, radius, fill, outline=None, width=1):
        d.rounded_rectangle(tuple(round(x*S) for x in box), radius*S, fill=fill,
                            outline=outline, width=width*S)

    def polygon(coords, fill):
        d.polygon(points(coords), fill=fill)

    def line(coords, fill, width):
        d.line(points(coords), fill=fill, width=width*S, joint="curve")

    # Scroll: prominent rolled crimson ends, black parchment with inset trim.
    rounded((48, 55, 367, 456), 32, "#110d12", "#0a0508", 9)
    rounded((56, 66, 357, 446), 24, "#291019", "#6d1429", 5)
    rounded((75, 86, 338, 425), 14, "#151118", "#b32c42", 4)
    rounded((84, 97, 329, 414), 10, "#201b23", "#501421", 2)
    # Dark center and restrained parchment highlights.
    polygon([(86, 100), (136, 100), (136, 414), (86, 414)], "#19151b")
    polygon([(312, 100), (328, 100), (328, 414), (312, 414)], "#100d12")
    line([(92, 122), (92, 388)], "#3b2c33", 3)
    line([(320, 122), (320, 388)], "#3b2c33", 3)
    for y in (54, 416):
        rounded((31, y, 377, y+43), 20, "#3d0e19", "#09060a", 5)
        rounded((35, y+3, 373, y+39), 17, "#82172d", "#c1374b", 3)
        rounded((50, y+7, 356, y+36), 12, "#240e17")
        line([(60, y+11), (345, y+11)], "#a52739", 4)
        line([(61, y+32), (344, y+32)], "#551020", 3)
        for x in (36, 349):
            rounded((x, y+4, x+23, y+39), 10, "#aa2940", "#4b0f1c", 3)
            line([(x+8, y+12), (x+8, y+30)], "#e0555c", 2)

    # Reuse the authentic compact white Kraken, preserving the silhouette.
    mark = Image.open(ROOT / "Media/pins/kraken.tga").convert("RGBA")
    alpha = mark.getchannel("A")
    alpha = alpha.crop(alpha.getbbox()).resize((192*S, 192*S), Image.Resampling.LANCZOS)
    # Subtle black backing makes the white mark readable at 16 px.
    shadow = Image.new("RGBA", alpha.size, "#050407")
    shadow.putalpha(alpha)
    white = Image.new("RGBA", alpha.size, "#ffffff")
    white.putalpha(alpha)
    img.alpha_composite(shadow, (113*S, 164*S))
    img.alpha_composite(white, (109*S, 157*S))

    # Quill: angled red feather with stepped barbs, dark outline, bright shaft.
    outline = [(289,466),(310,392),(319,349),(326,317),(322,271),(334,232),
        (350,205),(344,188),(368,156),(389,143),(382,131),(411,103),
        (436,88),(476,54),(477,92),(470,128),(457,154),(440,166),
        (457,170),(443,204),(426,223),(408,234),(421,242),(398,270),
        (375,282),(387,293),(365,321),(342,338),(329,394),(302,470)]
    polygon(outline, "#0b0509")
    feather = [(298,456),(318,390),(325,346),(333,313),(329,272),(341,235),
        (356,205),(351,190),(374,161),(396,145),(391,133),(416,109),
        (441,92),(469,67),(469,94),(463,126),(452,149),(431,170),
        (448,176),(435,201),(422,216),(399,234),(413,244),(393,264),
        (366,284),(379,295),(360,316),(336,334),(322,390),(301,458)]
    polygon(feather, "#a81e39")
    polygon([(325,346),(333,313),(329,272),(341,235),(356,205),(351,190),
             (374,161),(396,145),(391,133),(416,109),(441,92),(469,67),
             (421,162),(390,228),(360,284),(336,334)], "#d13a4c")
    polygon([(469,67),(452,149),(431,170),(448,176),(435,201),(422,216),
             (399,234),(413,244),(393,264),(366,284),(379,295),(360,316),
             (336,334),(390,228),(421,162)], "#6f1128")
    for coords in [[(358,264),(338,254)],[(374,228),(349,214)],[(390,194),(375,175)],
                   [(412,153),(400,139)],[(420,163),(449,155)],[(395,210),(434,192)],
                   [(374,250),(402,237)],[(353,292),(380,282)]]:
        line(coords, "#5d1024", 4)
    line([(299,458),(323,376),(343,316),(370,258),(398,203),(432,145),(467,77)],
         "#f36a6b", 6)
    line([(300,458),(323,376),(343,316)], "#ffc0a9", 2)

    # True native formats: multi-resolution Windows icon and macOS app icon.
    img.resize((256,256), Image.Resampling.LANCZOS).save(out / "blacktide-console.png")
    img.save(out / "blacktide-console.ico", sizes=[(16,16),(24,24),(32,32),(48,48),(64,64),(128,128),(256,256)])
    img.save(out / "blacktide-console.icns")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("output", type=Path)
    make_icon(p.parse_args().output)
