"""Model sheet drawn before any mesh exists: front, side and back, ink lines and flat colour.
blender --background --python draw.py -- <name> <out.png>"""
import sys, os, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, bpy
from shape import *
from figure import Ink, BONES
from sculpt import bounds, gradient
from preview import hexa, linear

FONT = {"A": "0e11111f111111", "B": "0f11110f11110f", "C": "0e11010101110e", "D": "0f11111111110f", "E": "1f01010f01011f", "F": "1f01010f010101", "G": "0e11011d11110e", "H": "1111111f111111",
        "I": "0e04040404040e", "K": "11090503050911", "L": "0101010101011f", "M": "111b1515111111", "N": "11131519111111", "O": "0e11111111110e", "P": "0f11110f010101", "R": "0f11110f050911",
        "S": "1e01010e10100f", "T": "1f040404040404", "U": "1111111111110e", "V": "11111111110a04", "W": "11111115151b11", "X": "11110a040a1111", "Y": "11110a04040404", " ": "00000000000000",
        "J": "1c08080808090 6".replace(" ", ""), "Q": "0e11111115091 6".replace(" ", ""), "Z": "1f10080402011f", "1": "0406040404040e", "2": "0e11100804021f", "0": "0e11191513110e", "5": "1f010f1010110e", "M ": ""}

def write(page, text, x, y, size=2, ink=(.16, .15, .18)):
    for c in text.upper():
        rows = FONT.get(c, FONT[" "])
        for r in range(7):
            bits = int(rows[r * 2:r * 2 + 2], 16)
            for b in range(5):
                if bits >> b & 1:
                    page[y + r * size:y + (r + 1) * size, x + b * size:x + (b + 1) * size] = ink
        x += 6 * size

def view(pieces, boxes, look, right, toward, size, scale, middle, floor):
    """Orthographic drawing. toward points to the eye."""
    w, h = size
    depth = np.full((h, w), -9.0, dtype=np.float32)
    owner = np.full((h, w), -1)
    normal = np.zeros((h, w, 3), dtype=np.float32)
    rgb = np.ones((h, w, 3), dtype=np.float32)
    right, toward = V(*right), V(*toward)
    for i, (piece, (lo, hi)) in enumerate(zip(pieces, boxes)):
        corners = np.array([[x, y, z] for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])])
        u, d = corners @ right, corners @ toward
        x0, x1 = int(np.floor((u.min() - middle) * scale + w / 2)), int(np.ceil((u.max() - middle) * scale + w / 2))
        y0, y1 = int(np.floor(h - floor - hi[1] * scale)), int(np.ceil(h - floor - lo[1] * scale))
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, w), min(y1, h)
        xs, ys = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1))
        xs, ys = xs.ravel(), ys.ravel()
        p = right * (((xs + .5 - w / 2) / scale + middle)[:, None]) + V(0, 1, 0) * (((h - floor - ys - .5) / scale)[:, None]) + toward * d.max()
        p = p.astype(np.float32)
        t = np.zeros(len(p), dtype=np.float32)
        live = np.arange(len(p))
        done = []
        for _ in range(60):
            g = piece.shape(p[live] - toward * t[live, None])
            hit = g < .0008
            done.append(live[hit])
            t[live[~hit]] += np.maximum(g[~hit] * .85, .0008)
            live = live[~hit]
            live = live[t[live] < np.ptp(d) + .02]
            if not len(live):
                break
        k = np.concatenate(done)
        if not len(k):
            continue
        q = p[k] - toward * t[k, None]
        z = q @ toward
        near = z > depth[ys[k], xs[k]]
        k, q, z = k[near], q[near], z[near]
        if not len(k):
            continue
        n = gradient(piece.shape, q, .002)
        ink = Ink(len(q))
        if piece.paint:
            piece.paint(ink, q, n)
        a, b, c = look[piece.region]
        base = a + (b - a) * ink.second[:, None]
        base = base + (c - base) * ink.accent[:, None]
        base = base * (1 + (np.array([1, .5, .42]) - 1) * ink.warm[:, None]) * np.clip(ink.shade, 0, 1.9)[:, None]
        lit = n @ unit(right * -.45 + toward * .75 + V(0, .75, 0))
        base = base * np.where(lit > .12, 1.0, np.where(lit > -.12, .80, .66))[:, None]
        base = np.clip(base, 0, 1)
        yy, xx = ys[k], xs[k]
        depth[yy, xx], owner[yy, xx], normal[yy, xx] = z, i, n
        rgb[yy, xx] = np.where(base <= .0031308, base * 12.92, 1.055 * base ** (1 / 2.4) - .055)
    line = np.zeros((h, w), dtype=bool)
    for dx, dy in ((1, 0), (0, 1)):
        a = np.s_[:h - dy, :w - dx]
        b = np.s_[dy:, dx:]
        edge = (owner[a] != owner[b]) | (np.abs(depth[a] - depth[b]) > .018) | ((normal[a] * normal[b]).sum(-1) < .45) & (owner[a] >= 0) & (owner[b] >= 0)
        line[a] |= edge
        outer = (owner[a] < 0) != (owner[b] < 0)
        line[b] |= outer
        line[a] |= outer
    rgb[line] = rgb[line] * .12 + np.array([.09, .07, .10]) * .88
    return rgb, (owner >= 0) | line

def main():
    name, out = sys.argv[sys.argv.index("--") + 1:][:2]
    began = time.time()
    from cast import CAST
    if name in CAST:
        figure, pieces, looks = CAST[name]()
        top = figure.center[1] + figure.hh * .62
    else:
        from animals import ANIMALS
        joints, bones, pieces, looks = ANIMALS[name]()
        top = None
    look = np.array([[hexa(c) for c in r] for r in looks[0]], dtype=np.float32)
    boxes = [bounds(p.shape, (-1.1, -.05, -.9), (1.1, 2.2, 1.2)) for p in pieces]
    lo, hi = np.min([b[0] for b in boxes], 0), np.max([b[1] for b in boxes], 0)
    tall = hi[1]
    scale = 560 / max(tall, .1)
    widths = [np.ptp((lo[0], hi[0])), np.ptp((lo[2], hi[2])), np.ptp((lo[0], hi[0]))]
    w = [int(k * scale) + 24 for k in widths]
    page = np.empty((660, sum(w) + 40, 3), dtype=np.float32)
    page[:] = (.965, .945, .90)
    x = 20
    for (label, right, toward), width in zip((("FRENTE", (1, 0, 0), (0, 0, 1)), ("LADO", (0, 0, -1), (1, 0, 0)), ("COSTAS", (-1, 0, 0), (0, 0, -1))), w):
        middle = 0 if label != "LADO" else -(lo[2] + hi[2]) / 2
        rgb, mask = view(pieces, boxes, look, right, toward, (width, 600), scale, middle, 16)
        page[606 - 24, x + 6:x + width - 6] = (.55, .52, .50)
        part = page[0:600, x:x + width]
        part[mask] = rgb[mask]
        write(page, label, x + width // 2 - len(label) * 6, 622)
        x += width
    write(page, name, 14, 10)
    img = bpy.data.images.new("d", page.shape[1], page.shape[0])
    full = np.ones((*page.shape[:2], 4), dtype=np.float32)
    full[..., :3] = page
    img.pixels.foreach_set(full[::-1].ravel()); img.filepath_raw = out; img.file_format = "PNG"; img.save()
    print(name, page.shape[1], "%.1fs" % (time.time() - began))

main()
