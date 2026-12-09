#!/usr/bin/env python3
"""Original procedural journal materials, no game or external assets."""
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[1] / "Media" / "deeds"
OUT.mkdir(exist_ok=True)
rng = np.random.default_rng(1440)

def material(name, w, h, base, points, edge, grain=3):
    mask = Image.new("L", (w,h))
    ImageDraw.Draw(mask).polygon(points, fill=255)
    yy, xx = np.mgrid[:h,:w]
    smooth = np.array(Image.fromarray(rng.integers(0,256,(16,16),dtype=np.uint8)).resize((w,h),Image.Resampling.BICUBIC),dtype=float)
    shade = 0.09*(smooth-128)+rng.normal(0,grain,(h,w))
    border = np.minimum.reduce([xx,yy,w-1-xx,h-1-yy])
    shade -= edge*np.exp(-border/13)
    data=np.uint8(np.clip(np.array(base)[None,None,:]+shade[:,:,None],0,255))
    im=Image.fromarray(data,"RGB").convert("RGBA"); im.putalpha(mask)
    im.save(OUT / (name+".tga"))
    return im

material("journalPage",512,512,(216,189,145),[(3,5),(110,2),(260,5),(510,1),(507,180),(511,365),(508,507),(390,511),(217,507),(4,510),(1,315),(4,140)],35)
material("mapPaper",512,256,(219,198,154),[(4,6),(150,4),(350,6),(508,3),(506,92),(510,174),(507,251),(360,253),(170,249),(3,253),(7,140),(2,78)],24)
material("bookmark",256,64,(30,28,27),[(0,3),(244,3),(255,32),(244,61),(0,61),(8,32)],14,2)
material("bookmarkSelected",256,64,(81,38,34),[(0,3),(244,3),(255,32),(244,61),(0,61),(8,32)],14,2)
im=material("tape",128,32,(202,170,115),[(3,4),(27,2),(51,5),(126,2),(123,16),(126,29),(68,27),(28,30),(2,27),(5,16)],12,2)
# translucent old adhesive with fine creases
a=np.array(im.getchannel("A")); im.putalpha(Image.fromarray(np.uint8(a*.78)))
im.save(OUT/"tape.tga")
