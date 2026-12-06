"""Deterministic neutral crest layers. No external assets or dependencies."""
import math
import random
import struct
from pathlib import Path

SIZE = 256
SHAPES = {
    "shield": [(38, 33), (128, 18), (218, 33), (210, 126), (194, 177), (164, 211), (128, 238), (92, 211), (62, 177), (46, 126)],
    "round": [(128 + 106*math.sin(i*math.tau/80), 128 - 106*math.cos(i*math.tau/80)) for i in range(80)],
    "banner": [(39, 25), (217, 25), (217, 229), (128, 190), (39, 229)],
    "triangle": [(128, 18), (239, 226), (17, 226)],
    "diamond": [(128, 15), (238, 128), (128, 241), (18, 128)],
    "kite": [(128, 16), (222, 49), (206, 137), (128, 244), (50, 137), (34, 49)],
}
MATERIALS = ("iron", "oak", "leather", "cloth", "bronze", "obsidian")


def clamp(n, lo=0, hi=255):
    return max(lo, min(hi, n))


def distance(x, y, poly):
    inside = False
    closest = 1e9
    a = poly[-1]
    for b in poly:
        ax, ay = a
        bx, by = b
        dx, dy = bx-ax, by-ay
        t = clamp(((x-ax)*dx+(y-ay)*dy)/(dx*dx+dy*dy), 0, 1)
        closest = min(closest, (x-ax-t*dx)**2+(y-ay-t*dy)**2)
        if (ay>y) != (by>y) and x < ax+(y-ay)*dx/dy:
            inside = not inside
        a = b
    return math.sqrt(closest) * (1 if inside else -1)


def write_tga(path, pixels):
    # Top-origin BGRA, 8-bit alpha; power-of-two dimensions for the client.
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    path.write_bytes(header + pixels)


def generate(destination):
    """Emit body, neutral forged rim, and optional rivets per shape."""
    destination = Path(destination)
    destination.mkdir(parents=True, exist_ok=True)
    rng = random.Random(7461)
    noise = [rng.uniform(-1, 1) for _ in range(SIZE*SIZE)]
    for shape, poly in SHAPES.items():
        dists = [106-math.hypot(x+.5-128,y+.5-128) if shape=="round" else
                 distance(x+.5,y+.5,poly) for y in range(SIZE) for x in range(SIZE)]
        layers = {name: bytearray() for name in (*MATERIALS, "rim", "rivets")}
        # Rivets are placed along the complete perimeter, not on the symbol.
        length = [math.dist(a,b) for a,b in zip(poly,poly[1:]+poly[:1])]
        perimeter = sum(length)
        rivets = []
        count = 10 if shape == "round" else 8
        for i in range(count):
            run = (i+.25)*perimeter/count
            for j, span in enumerate(length):
                if run <= span:
                    a,b = poly[j], poly[(j+1)%len(poly)]
                    k=run/span
                    x,y=a[0]+(b[0]-a[0])*k,a[1]+(b[1]-a[1])*k
                    # The nearest inward direction follows the edge's normal.
                    dx,dy=(b[0]-a[0])/span,(b[1]-a[1])/span
                    rivets.append((x-dy*5.7,y+dx*5.7))
                    break
                run -= span
        for idx,d in enumerate(dists):
            x,y=idx%SIZE,idx//SIZE
            light=1-.22*(x+y)/SIZE
            n=noise[idx]
            alpha=int(clamp((d+.5)*255))
            body_alpha=int(clamp((d-7+.5)*255))
            grain=math.sin(x*.25+math.sin(y*.055)*1.7)
            wood=math.sin(x*.6+math.sin(y*.045)*2.3)
            vals={
                "iron": (205+16*n+13*grain)*light,
                "oak": (205+23*wood+8*n-34*(x%43<2))*light,
                "leather": (201+22*n+8*math.sin(x*.43)*math.sin(y*.38))*light,
                "cloth": (205+15*n+10*((x%3==0)+(y%3==0)))*light,
                "bronze": (214+17*n+12*grain)*light,
                "obsidian": (195+8*n+20*math.sin(x*.045+y*.04))*light,
            }
            for name,v in vals.items():
                q=int(clamp(v));layers[name].extend((q,q,q,body_alpha))
            rim_alpha=min(alpha,int(clamp((11.5-d)*255)))
            bevel=210 if d < 2.5 else 133 if d > 8 else 224
            q=int(clamp((bevel+16*n)*light));layers["rim"].extend((q,q,q,rim_alpha))
            r=min(math.hypot(x+.5-a,y+.5-b) for a,b in rivets)
            ra=int(clamp((3.7-r)*255))
            q=int(clamp(235-45*r+30*(x+y)%17)) if ra else 0
            layers["rivets"].extend((q,q,q,ra))
        for name, pixels in layers.items():
            write_tga(destination/f"{shape}_{name}.tga", pixels)


if __name__ == "__main__":
    import argparse
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination",type=Path)
    generate(parser.parse_args().destination)
