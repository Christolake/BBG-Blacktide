#!/usr/bin/env python3
"""Profession icons from the Discord set (one JPG per profession, round badge
on a dark textured background).

  Media/professions/<name>.tga        128 px: the badge without its background,
                                      every ring scaled to the same size (radius
                                      96 of 256), parts of the design that leave
                                      the ring kept (Alchemy's vial, the pick...)
  Media/professions/small/<name>.tga  64 px: the design alone, no ring and no
                                      disc colour (Workshop, like the class icons)

The ring is fitted on the outermost edge seen from the centre (a robust
median, then a least-squares circle). The small version uses GrabCut seeded
with the ring as background; Alchemy, Fishing and Herbalism use colour rules
(their disc shares colours with the design). Leatherworking's design is the
leather disc itself.

Run: python development/profession_icon_assets.py <folder with the JPGs>
Needs Pillow, numpy, scipy and opencv-python-headless.
"""
import numpy as np
def ring(a, bg, S):
    d=np.abs(a-bg).max(axis=2)
    def edges(cx,cy):
        pts=[]
        for t in np.linspace(0,2*np.pi,720,endpoint=False):
            for rr in np.arange(S*.49,S*.2,-1):
                x=int(cx+rr*np.cos(t)); y=int(cy+rr*np.sin(t))
                if 0<=x<S and 0<=y<S and d[y,x]>40:
                    pts.append((cx+rr*np.cos(t),cy+rr*np.sin(t),rr)); break
        return np.array(pts)
    cx=cy=S/2
    for _ in range(3):
        p=edges(cx,cy)
        med=np.median(p[:,2])
        q=p[np.abs(p[:,2]-med)<med*.04]
        # least squares circle
        A=np.c_[2*q[:,0],2*q[:,1],np.ones(len(q))]
        b=q[:,0]**2+q[:,1]**2
        sol=np.linalg.lstsq(A,b,rcond=None)[0]
        cx,cy=sol[0],sol[1]; r=np.sqrt(sol[2]+cx*cx+cy*cy)
    return cx,cy,r

import glob, numpy as np, cv2
from PIL import Image, ImageFilter
from scipy.ndimage import label, binary_fill_holes, binary_opening, binary_dilation, binary_erosion
import sys
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
fs=sorted(glob.glob(str(Path(sys.argv[1])/"*.jpg")))
NAMES={"Alchemy":"alchemy","Blacksmith":"blacksmithing","Cooking":"cooking","Enchanter":"enchanting","Engineer":"engineering",
  "First Aid":"firstaid","Fishing":"fishing","Herbalism":"herbalism","Leatherworking":"leatherworking","Mining":"mining",
  "Skinning":"skinning","Tailoring":"tailoring"}
(ROOT/"Media/professions/small").mkdir(parents=True,exist_ok=True)
S=512; OUT=256; RO=96
prevA=Image.new("RGBA",(6*130,2*130),(52,44,44,255))
prevB=Image.new("RGBA",(6*130,2*130),(52,44,44,255))
MODE={}
RULES={
  # the vial: glass, liquid and brass; not the purple night behind it
  "Alchemy": lambda H,S,V: ~(((H>=230)&(H<=320)&(V<0.75))|(V<0.22)),
  # hook (pale metal), worm (pink), line; not the teal water
  "Fishing": lambda H,S,V: ((S<0.38)&(V>0.34)&~((H>=150)&(H<=200)&(S>0.22)))|(((H<=25)|(H>=320))&(S>0.25)&(V>0.35)),
  # bright leaves and the brown branch; not the dark green behind
  "Herbalism": lambda H,S,V: ((H>=55)&(H<=150)&(V>0.30)&(S>0.30))|((H<=45)&(V>0.18)&(S>0.25)),
}
for n,f in enumerate(fs):
    name=f.replace("\\","/").split("/")[-1][:-4]
    im=Image.open(f); im.draft("RGB",(S,S)); im=im.convert("RGB"); a=np.array(im).astype(np.int16)
    border=np.concatenate([a[:8].reshape(-1,3),a[-8:].reshape(-1,3),a[:,:8].reshape(-1,3),a[:,-8:].reshape(-1,3)])
    bg=np.median(border,axis=0)
    cx,cy,r=ring(a,bg,S)
    yy,xx=np.mgrid[0:S,0:S]; dist=np.sqrt((xx-cx)**2+(yy-cy)**2)
    d=np.abs(a-bg).max(axis=2)
    disk=dist<=r
    # parts of the design outside the ring: what stands out from the background and touches the ring
    out=binary_opening(d>45,iterations=2)&~disk
    lab,k=label(out|binary_dilation(disk,iterations=2))
    prot=(lab==lab[int(cy),int(cx)])&~disk
    prot=binary_fill_holes(prot|disk)&~disk
    alpha=np.clip(r+1-dist,0,1)
    pa=np.array(Image.fromarray((prot*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(.8))).astype(float)/255
    alpha=np.maximum(alpha,pa)
    rgba=np.dstack([a.astype(np.uint8),(alpha*255).astype(np.uint8)])
    # same ring size everywhere: scale ring radius r -> RO on an OUT canvas
    k=RO/r
    big=Image.fromarray(rgba).resize((round(S*k),round(S*k)),Image.LANCZOS)
    canvas=Image.new("RGBA",(OUT,OUT))
    canvas.alpha_composite(big,(round(OUT/2-cx*k),round(OUT/2-cy*k))) if False else canvas.paste(big,(round(OUT/2-cx*k),round(OUT/2-cy*k)),big)
    canvas.resize((128,128),Image.LANCZOS).save(ROOT/f"Media/professions/{NAMES[name]}.tga")
    t=canvas.copy(); t.thumbnail((126,126)); prevA.alpha_composite(t,((n%6)*130+2,(n//6)*130+2))
    # small: the design alone (grabCut inside the ring, outside parts kept)
    m=np.full((S,S),cv2.GC_PR_BGD,np.uint8)
    m[dist>r*0.86]=cv2.GC_BGD
    m[dist<r*0.30]=cv2.GC_PR_FGD
    m[prot]=cv2.GC_FGD
    # the disc's own colours (sampled just inside the ring) are background
    DISC_T,DISC_SOFT=MODE.get(name,(0,False))
    ann=(dist>r*0.70)&(dist<r*0.84)&~prot
    samp=a[ann].reshape(-1,3).astype(np.float32)
    _,_,cent=cv2.kmeans(samp,4,None,(cv2.TERM_CRITERIA_EPS+cv2.TERM_CRITERIA_MAX_ITER,20,1.0),3,cv2.KMEANS_PP_CENTERS)
    lab_img=cv2.cvtColor(a.astype(np.uint8),cv2.COLOR_RGB2LAB).astype(np.float32)
    cl=cv2.cvtColor(cent.reshape(1,-1,3).astype(np.uint8),cv2.COLOR_RGB2LAB).reshape(-1,3).astype(np.float32)
    near=np.min(np.stack([np.linalg.norm(lab_img-c,axis=2) for c in cl]),axis=0)
    inside=dist<r*0.86
    if DISC_T: m[inside&(near<DISC_T)]=cv2.GC_PR_BGD if DISC_SOFT else cv2.GC_BGD
    if DISC_T: m[inside&(near>DISC_T*2.2)&(dist<r*0.75)]=cv2.GC_PR_FGD
    bgd=np.zeros((1,65),np.float64); fgd=np.zeros((1,65),np.float64)
    img=np.ascontiguousarray(a.astype(np.uint8)[:,:,::-1])
    cv2.grabCut(img,m,None,bgd,fgd,6,cv2.GC_INIT_WITH_MASK)
    fg=(m==cv2.GC_FGD)|(m==cv2.GC_PR_FGD)
    if name in RULES:
        hsv=cv2.cvtColor(a.astype(np.uint8),cv2.COLOR_RGB2HSV).astype(int)
        H,Sat,V=hsv[:,:,0]*2,hsv[:,:,1]/255,hsv[:,:,2]/255
        fg=RULES[name](H,Sat,V)&(dist<r*0.86)|prot
    fg=binary_opening(fg,iterations=1 if name in RULES else 2)
    if name=="Fishing":
        from scipy.ndimage import binary_closing
        fg=binary_closing(fg,iterations=4)
    lab,kk=label(fg); 
    if kk:
        areas=np.bincount(lab.ravel()); areas[0]=0
        fg=np.isin(lab,[i for i in range(1,kk+1) if areas[i]>areas.max()*(0.01 if name in ("Fishing","Herbalism") else 0.05)])
    fg=binary_fill_holes(fg)
    sa=np.array(Image.fromarray((fg*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1))) 
    srgba=Image.fromarray(np.dstack([a.astype(np.uint8),sa]))
    bb=srgba.getbbox(); sm=srgba.crop(bb)
    sm.thumbnail((240,240),Image.LANCZOS)
    c2=Image.new("RGBA",(256,256)); c2.alpha_composite(sm,((256-sm.width)//2,(256-sm.height)//2))
    c2.resize((64,64),Image.LANCZOS).save(ROOT/f"Media/professions/small/{NAMES[name]}.tga")
    t=c2.copy(); t.thumbnail((126,126)); prevB.alpha_composite(t,((n%6)*130+2,(n//6)*130+2))
    print(name,"ok")
print("profession icons written")
