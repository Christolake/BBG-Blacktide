from PIL import Image,ImageDraw
import numpy as np
from pathlib import Path
import argparse
# Coarse semantic regions; chroma key inside these protects metal, parchment, bone and emblems.
regions = {
'warHorn': [[(112,166),(152,158),(165,172),(184,153),(175,132),(209,122),(217,157),(218,226),(170,244),(122,239),(111,216)]],
'rankRoster': [[(45,112),(75,105),(100,131),(87,157),(60,164)],[(134,65),(155,58),(188,78),(188,135),(139,128)],[(63,150),(106,150),(112,237),(64,242)],[(153,150),(181,149),(192,231),(151,239)]],
'rankRegulations': [[(158,103),(183,73),(213,59),(228,82),(191,124)],[(76,118),(107,115),(126,140),(114,165),(90,224),(51,227),(59,175),(60,143)]],
'guildLedger': [[(82,29),(158,25),(168,76),(81,76)],[(35,109),(64,112),(66,193),(35,217),(23,170)],[(185,110),(218,112),(233,203),(195,217)]],
'warchiefsTent': [[(25,22),(107,25),(95,92),(18,133)],[(35,121),(107,57),(127,51),(185,93),(213,134),(184,134),(165,121),(139,119),(111,124),(78,139)],[(24,152),(63,132),(104,124),(92,219),(28,223)],[(102,122),(153,124),(136,155),(132,188),(143,219),(97,225)],[(160,125),(210,128),(233,219),(169,227),(180,177),(167,152)]],
'coffers': [[(141,102),(173,101),(182,123),(169,134),(141,130),(138,114)]],
'companyIntelligence': [[(63,61),(97,63),(94,82),(63,86)],[(151,92),(186,90),(188,112),(154,116)],[(124,126),(155,125),(155,147),(124,151)],[(194,75),(220,67),(225,83),(208,111),(191,112)]],
'officersHandbook': [[(24,54),(69,40),(87,74),(104,126),(113,170),(124,214),(83,238),(58,213),(37,166),(23,116)],[(105,183),(133,187),(139,235),(108,242)]],
}
def smooth(lo,hi,x):
 t=np.clip((x-lo)/(hi-lo),0,1);return t*t*(3-2*t)
def split(im,polys):
 a=np.asarray(im.convert('RGBA'),dtype=np.float64)/255
 r,g,b,alpha=a.transpose(2,0,1);v=np.maximum.reduce([r,g,b]);d=v-np.minimum.reduce([r,g,b])
 h=np.abs((g-b)/np.maximum(d,1e-6)*60);s=d/np.maximum(v,1e-6)
 roi=Image.new('L',im.size); draw=ImageDraw.Draw(roi)
 for poly in polys:draw.polygon(poly,fill=255)
 mask=np.asarray(roi,dtype=float)/255*(r>=g)*(r>=b)*(1-smooth(12,25,h))*smooth(.22,.44,s)*smooth(.015,.04,v)
 mask[alpha==0]=0
 qa=np.round(alpha*mask*255)/255
 ba=np.divide(alpha-qa,1-qa,out=np.zeros_like(alpha),where=qa<1)
 base=a.copy();base[:,:,3]=ba
 shade=np.clip(r*1.65,0,1)
 fill=np.stack([shade,shade,shade,qa],axis=2)
 base[base[:,:,3]==0]=0;fill[qa==0]=0
 return [Image.fromarray(np.uint8(np.clip(np.round(z*255),0,255)),'RGBA') for z in (base,fill)]
def tinted(base,fill,hex):
 arr=np.array(fill);rgb=np.array([int(hex[i:i+2],16) for i in (0,2,4)])
 arr[:,:,:3]=np.uint8(np.round(arr[:,:,:3].astype(float)*rgb/255))
 return Image.alpha_composite(base,Image.fromarray(arr))
def main():
    parser = argparse.ArgumentParser(description="Split approved War Council masters into registered base and tint layers.")
    parser.add_argument("source", type=Path, help="Directory of original full-color 256x256 RGBA TGAs")
    parser.add_argument("output", type=Path, help="Destination for base and Fill TGAs")
    parser.add_argument("--preview", type=Path, help="Optional comparison PNG")
    args = parser.parse_args()
    if args.source.resolve() == args.output.resolve():
        parser.error("Source masters and output must be distinct directories")
    args.output.mkdir(parents=True, exist_ok=True)
    names = list(regions)
    out = Image.new("RGB", (1024, 3 * 536), "#252526")
    draw = ImageDraw.Draw(out)
    for i, name in enumerate(names):
        im = Image.open(args.source / (name + ".tga")).convert("RGBA")
        if im.size != (256, 256):
            raise ValueError(f"{name}: expected 256x256 master")
        base, fill = split(im, regions[name])
        base.save(args.output / (name + ".tga"))
        fill.save(args.output / (name + "Fill.tga"))
        for j, (label, color) in enumerate([
            ("ORIGINAL", None), ("SANGUINE / Blacktide", "a65c4e"),
            ("TIDESAGE / The Tide Rises", "48c7ad"),
        ]):
            y = j * 536
            draw.text((8, y + 5), label, fill="#e9d4a3")
            img = tinted(base, fill, color) if color else im
            out.paste(img, (i % 4 * 256, y + 24 + i // 4 * 256), img)
    if args.preview:
        out.save(args.preview)

if __name__ == "__main__":
    main()
