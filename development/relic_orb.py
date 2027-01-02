"""Bake the unmarked glass for the relic pilot."""
from math import atan2, cos, exp, hypot
from pathlib import Path
from struct import pack

def pixel(x,y):
    r,t=hypot(x,y),atan2(y,x)
    def glow(center,width):
        return exp(-((r-center)/width)**2)
    a=(.12+.33*r**5) if r<.75 else 0
    red,green,blue=10,38,65
    def layer(c,v):
        nonlocal red,green,blue,a
        v=min(1,v)
        out=v+a*(1-v)
        if out:
            red,green,blue=[(k*v+old*a*(1-v))/out for k,old in zip(c,(red,green,blue))]
            a=out
    layer((23,173,207),.22*glow(.72,.13)+.22*glow(.69,.045))
    layer((115,240,255),glow(.738,.009)*.92+glow(.71,.01)*(.45+.37*cos(3*t)))
    layer((214,255,255),glow(.63,.028)*exp(-((t-2.25)/.33)**2)*.9)
    layer((208,255,255),glow(.655,.019)*exp(-((t+.95)/.46)**2)*.7)
    return blue,green,red,a*255

def bake():
    size=256
    data=bytearray(pack("<BBB5xHHHHBB",0,0,2,0,0,size,size,32,8))
    for j in range(size):
        for i in range(size):
            samples=[pixel((i+u)/128-1,(j+v)/128-1) for u in (.25,.75) for v in (.25,.75)]
            data.extend(round(sum(channel)/4) for channel in zip(*samples))
    (Path(__file__).resolve().parents[1]/"Media"/"relicOrb.tga").write_bytes(data)

if __name__=="__main__":
    bake()
