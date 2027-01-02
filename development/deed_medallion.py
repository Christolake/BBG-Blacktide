"""Build a small round parchment marker with a wax seal for the minimap."""
from pathlib import Path
from math import hypot
from struct import pack

def pixel(x,y):
    r=hypot(x,y)
    if r>31: return (0,0,0,0)
    if r>29: return (34,15,7,255)
    if r>26: return (255,200+y,86+y,255)
    if r>24: return (100,54,15,255)
    c=(32,32+int((y+24)*.45),43,255)
    x,y=.94*x-.34*y,.34*x+.94*y
    # Rolled edges and an illuminated page.
    if abs(x)<15 and abs(y)<18:
        c=(66,34,12,255)
        if abs(x)<13 and abs(y)<16:
            c=(255,221+int(x*.9),146+int(x*2),255)
            if -9<x<9 and any(abs(y-line)<1.1 for line in (9,4,-1)):
                c=(134,73,31,255)
    for end in (-16,16):
        dy=y-end
        if abs(x)<17 and abs(dy)<4:
            c=(78,37,9,255)
            if abs(x)<15 and abs(dy)<2.6:
                c=(255,215+int(dy*12),122+int(dy*24),255)
    # Red hanging ribbons and a raised wax impression.
    if -22<y<-9 and abs(abs(x-8)-(-y-7)*.36)<2.5:
        c=(188,26,17,255)
    d=hypot(x-8,y+9)
    if d<8: c=(77,18,8,255)
    if d<6.5: c=(245,57,24,255)
    if d<4.5: c=(168,15,10,255)
    if abs(x-8)+abs(y+9)<3.4: c=(255,198,84,255)
    return c

def bake():
    data=bytearray(pack("<BBB5xHHHHBB",0,0,2,0,0,64,64,32,8))
    for y in range(-32,32):
        for x in range(-32,32):
            samples=[pixel(x+(i+.5)/4,y+(j+.5)/4) for i in range(4) for j in range(4)]
            r,g,b,a=[round(sum(v)/16) for v in zip(*samples)]
            data.extend((b,g,r,a))
    (Path(__file__).resolve().parents[1]/"Media"/"deedMedallion.tga").write_bytes(data)

if __name__=="__main__":
    bake()
