"""Export emblem-free, registered pilot textures without changing the surrounding art."""
import argparse
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi
from war_council_layers import split, regions

# Bounds surround only the old Kraken, not the metal fittings or trim.
SURFACES = {
    "warchiefsTent": [(44,49),(74,48),(80,71),(73,87),(54,95),(44,85)],
    "officersHandbook": [(105,51),(155,48),(188,78),(192,105),(180,137),(170,157),(125,151),(103,110)],
}

def clean(master, name):
    arr = np.asarray(master.convert("RGBA")).copy()
    rgb = arr[:,:,:3].astype(float)
    r,g,b = rgb.transpose(2,0,1)
    roi = Image.new("L", master.size)
    ImageDraw.Draw(roi).polygon(SURFACES[name], fill=255)
    # The original insignia is ivory; retain surrounding red cloth and leather.
    target = (np.asarray(roi)>0) & (g>65) & (g>r*.59) & (b>r*.32)
    mask = ndi.binary_dilation(target, iterations=2) & (np.asarray(roi)>0)
    # Inpaint only the insignia, using adjacent real material as the boundary.
    indices = ndi.distance_transform_edt(mask, return_distances=False, return_indices=True)
    nearest = rgb[tuple(indices)]
    smooth = nearest.copy()
    for _ in range(90):
        for k in range(3):
            smooth[:,:,k][mask] = ndi.gaussian_filter(smooth[:,:,k], .9)[mask]
    # Recover small-scale detail from neighboring material instead of a flat patch.
    detail = rgb - ndi.gaussian_filter(rgb,(1.3,1.3,0))
    grain = detail[tuple(indices)]
    replacement = np.clip(smooth + grain*.35,0,255)
    arr[:,:,:3][mask] = replacement[mask].astype("uint8")
    return Image.fromarray(arr,"RGBA")

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path);p.add_argument("output",type=Path)
    a=p.parse_args()
    a.output.mkdir(parents=True,exist_ok=True)
    for name in SURFACES:
        master=Image.open(a.source/(name+".tga"))
        assert master.size==(256,256)
        base,fill=split(clean(master,name),regions[name])
        base.save(a.output/(name+"Heraldry.tga"))
        fill.save(a.output/(name+"HeraldryFill.tga"))
if __name__=="__main__":
    main()
