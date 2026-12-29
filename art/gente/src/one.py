"""Builds one member of the cast: blender --background --python one.py -- <name> <out dir> [size]"""
import sys, os, time, pickle
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from figure import BONES
from sculpt import assemble, raster
from preview import hexa, tint, show

def main():
    name, out = sys.argv[sys.argv.index("--") + 1:][:2]
    size = int((sys.argv[sys.argv.index("--") + 1:] + ["1024"])[2])
    began = time.time()
    from cast import CAST
    try:
        from animals import ANIMALS
    except ImportError:
        ANIMALS = {}
    if name in CAST:
        figure, pieces, looks = CAST[name]()
        joints, bones = figure.J, BONES
    else:
        joints, bones, pieces, looks = ANIMALS[name]()
        size //= 2
    levels, page, scale = assemble(pieces, joints, bones, size)
    if name in CAST and name != "wheels":
        import props
        props.add(levels, page, bones, max(.8, levels[0]["p"][:, 1].max() / 1.78))
    colours = np.array([[[hexa(c) for c in region] for region in look] for look in looks], dtype=np.float32)
    os.makedirs(out, exist_ok=True)
    with open(f"{out}/{name}.pickle", "wb") as f:
        pickle.dump(dict(name=name, levels=levels, page=page, looks=colours, raw=looks, joints={k: np.array(v) for k, v in joints.items()}, bones=bones), f)
    print(name, "tris", [len(l["t"]) for l in levels], "verts", [len(l["p"]) for l in levels], "texels/m %.0f" % scale, "%.1fs" % (time.time() - began))
    t = levels[0]["t"][:, ::-1]
    who, _ = raster(t, levels[0]["uv"][t], size)
    region = np.zeros(page.shape[:2], dtype=int)
    region[who >= 0] = levels[0]["region"][t[who[who >= 0]][:, 0]]
    h = levels[0]["p"][:, 1].max()
    rgb = tint(page, region, colours[0])
    show([(levels[0], rgb)], f"{out}/{name}.png", size=(720, 640), turnings=(0, 150), spacing=h * .75, distance=h * 3.3, target=(0, h * .5, 0), angle=18, lift=.12, lens=62)
    if name in CAST:
        c = figure.center
        show([(levels[0], tint(page, region, colours[1]))], f"{out}/{name}_face.png", size=(480, 480), target=(0, c[1] - .02, 0), distance=1.15, angle=24, lift=.08)

main()
