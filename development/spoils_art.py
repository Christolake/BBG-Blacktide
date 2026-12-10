#!/usr/bin/env python3
"""Export registered RGBA armour/cloth layers from the original Spoils icon."""
from pathlib import Path
from PIL import Image, ImageDraw
import numpy as np
from war_council_layers import split, tinted

ROOT = Path(__file__).resolve().parents[1]
source = Image.open(ROOT / "Art/spoilsOfWar.png").convert("RGBA")
# One semantic region: the lower red cloth. Keep the axe leather, steel,
# bronze buckles and tally parchment in fixed original colors.
roi = [(80,740),(160,730),(300,830),(320,910),(555,891),(680,860),
       (740,815),(800,801),(872,818),(1000,747),(1085,735),(1106,813),
       (1099,942),(1050,1005),(1000,1060),(930,1070),(861,1050),
       (850,1248),(615,1253),(596,1054),(480,1054),(250,1170),(75,1140)]
# Coordinates above are in the original 1254px source; scale with the source.
assert source.size == (1254,1254)
alpha=np.asarray(source.getchannel("A"))
yy,xx=np.where(alpha>12)
box=(max(0,int(xx.min())-2),max(0,int(yy.min())-2),
     min(source.width,int(xx.max())+3),min(source.height,int(yy.max())+3))
crop=source.crop(box)
w,h=crop.size
scale=218/max(w,h)
nw,nh=round(w*scale),round(h*scale)
dx,dy=(256-nw)//2,(256-nh)//2
master=Image.new("RGBA",(256,256))
master.paste(crop.resize((nw,nh),Image.Resampling.LANCZOS),(dx,dy))
region=[(round((x-box[0])*nw/w+dx),round((y-box[1])*nh/h+dy)) for x,y in roi]
base,fill=split(master,[region])
m,b,f=map(np.asarray,(master,base,fill))
assert np.array_equal(f[:,:,0],f[:,:,1]) and np.array_equal(f[:,:,1],f[:,:,2])
assert 1000 < np.count_nonzero(f[:,:,3]) < np.count_nonzero(m[:,:,3])
fixed=(f[:,:,3]==0)&(m[:,:,3]>0)
assert np.array_equal(b[fixed],m[fixed])
assert np.max(np.abs(np.asarray(Image.alpha_composite(base,fill))[:,:,3].astype(int)-m[:,:,3]))<=1
out=ROOT/"Media"/"spoils"
out.mkdir(exist_ok=True)
base.save(out/"spoilsOfWar.tga")
fill.save(out/"spoilsOfWarFill.tga")
preview=Image.new("RGB",(1024,300),"#252526")
d=ImageDraw.Draw(preview)
for i,(label,color) in enumerate((("Original",None),("Sanguine","a65c4e"),("Tidesage","48c7ad"),("Argentum","d5f5ff"))):
    pic=tinted(base,fill,color) if color else master
    preview.paste(pic,(i*256,24),pic)
    d.text((i*256+10,5),label,fill="#e9d4a3")
preview.save(ROOT/"docs/visual-reference/spoils-of-war-themes.jpg",quality=94)
