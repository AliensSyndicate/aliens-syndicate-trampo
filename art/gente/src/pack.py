"""Joins the cast into the files the game's importer reads: pack.py -- <people dir> <out dir>"""
import sys, os, json, pickle
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import bpy
from cast import CAST

SIZE, ACROSS, DOWN, ROWS, STEP = 1024, 6, 4, 2048, 57
BEASTS = ["dog", "pup", "cat", "pigeon"]

def spread(page, used, rounds=10):
    """Grows every painted island so that small mip levels never pick the background."""
    page, used = page.copy(), used.copy()
    for _ in range(rounds):
        total, count = np.zeros_like(page), np.zeros(used.shape, dtype=np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            u = np.roll(used, (dy, dx), (0, 1))
            total += np.roll(page, (dy, dx), (0, 1)) * u[..., None]; count += u
        new = ~used & (count > 0)
        page[new] = total[new] / count[new][:, None]
        used |= new
    return page

def encode(c):
    return np.where(c <= .0031308, c * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - .055)

def main():
    src, out = sys.argv[sys.argv.index("--") + 1:][:2]
    os.makedirs(out, exist_ok=True)
    names = list(CAST) + BEASTS
    from sculpt import raster
    atlas = np.zeros((DOWN * SIZE, ACROSS * SIZE, 4), dtype=np.float32); atlas[..., 0] = .5
    frames, looks, blob, info, first_frame = [], [], bytearray(), [], 0
    def put(a):
        at = len(blob); blob.extend(a.tobytes()); return [at, a.size]
    for i, name in enumerate(names):
        with open(f"{src}/{name}.pickle", "rb") as f:
            d = pickle.load(f)
        with open(f"{src}/{name}.clips", "rb") as f:
            rows, clips = pickle.load(f)
        page = d["page"]
        size = page.shape[0]
        t = d["levels"][0]["t"]
        used = raster(t, d["levels"][0]["uv"][t], size)[0] >= 0
        page = spread(page, used)
        layer = min(i, len(CAST))
        if name in BEASTS:
            k = BEASTS.index(name); corner = np.array([k % 2, k // 2]) * .5; ratio = .5
        else:
            corner, ratio = np.zeros(2), 1.0
        # Pages are stored bottom up in Blender's way; the game reads them top down.
        y0 = (layer // ACROSS) * SIZE + int(corner[1] * SIZE); x0 = (layer % ACROSS) * SIZE + int(corner[0] * SIZE)
        atlas[y0:y0 + size, x0:x0 + size] = page
        meshes = []
        for level in d["levels"]:
            n = len(level["p"])
            paint = np.stack([level["ids"][:, 0], level["ids"][:, 1], np.round(level["w"] * 255), level["region"]], 1).astype(np.uint8)
            uv = level["uv"] * ratio + corner
            normal = level["n"] / np.maximum(np.linalg.norm(level["n"], axis=1, keepdims=True), 1e-9)
            meshes.append(dict(p=put(level["p"].astype(np.float32)), n=put(normal.astype(np.float32)), uv=put(uv.astype(np.float32)), c=put(paint), t=put(level["t"].astype(np.int32))))
        wide = np.zeros((len(rows), STEP, 4), dtype=np.float16)
        wide[:, :rows.shape[1] * 3] = rows.reshape(len(rows), -1, 4)
        frames.append(wide)
        colours = np.concatenate([encode(np.clip(d["looks"], 0, 1)).reshape(len(d["looks"]), 24, 3), np.full((len(d["looks"]), 24, 1), layer / 255)], 2)
        info.append(dict(name=name, meshes=meshes, look=len(looks) and sum(len(l) for l in looks), looks=len(colours), height=float(d["levels"][0]["p"][:, 1].max()),
                         clips={c: [first_frame + a[0], *a[1:]] for c, a in clips.items()}))
        looks.append(colours); first_frame += len(rows)
    every = np.concatenate(frames)
    columns = -(-len(every) // ROWS)
    sheet = np.zeros((ROWS, columns * STEP, 4), dtype=np.float16)
    for c in range(columns):
        part = every[c * ROWS:(c + 1) * ROWS]
        sheet[:len(part), c * STEP:(c + 1) * STEP] = part
    table = np.round(np.concatenate(looks) * 255).astype(np.uint8)
    head = dict(types=info, bones=dict(width=columns * STEP, height=ROWS, data=put(sheet)), looks=dict(width=24, height=len(table), data=put(table)))
    open(f"{out}/cast.bin", "wb").write(blob)
    json.dump(head, open(f"{out}/cast.json", "w"))
    img = bpy.data.images.new("pages", ACROSS * SIZE, DOWN * SIZE, alpha=True, float_buffer=False)
    img.colorspace_settings.name = "Non-Color"; img.alpha_mode = "CHANNEL_PACKED"
    img.pixels.foreach_set(atlas[::-1].ravel())
    img.filepath_raw = f"{out}/pages.png"; img.file_format = "PNG"; img.save()
    print("types", len(info), "frames", len(every), "looks", len(table), "bytes", len(blob))
main()
