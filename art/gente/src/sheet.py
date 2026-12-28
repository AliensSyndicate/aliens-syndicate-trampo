"""Joins pictures into one: blender --background --python sheet.py -- out.png columns a.png b.png ..."""
import sys, bpy, numpy as np
out, cols, *files = sys.argv[sys.argv.index("--") + 1:]
cols = int(cols)
tiles = []
for f in files:
    i = bpy.data.images.load(f)
    a = np.empty(len(i.pixels), dtype=np.float32); i.pixels.foreach_get(a)
    tiles.append(a.reshape(i.size[1], i.size[0], 4)[::-1])
h, w = max(t.shape[0] for t in tiles), max(t.shape[1] for t in tiles)
rows = -(-len(tiles) // cols)
page = np.ones((rows * h, cols * w, 4), dtype=np.float32)
for n, t in enumerate(tiles):
    page[n // cols * h:n // cols * h + t.shape[0], n % cols * w:n % cols * w + t.shape[1]] = t
img = bpy.data.images.new("s", cols * w, rows * h)
img.pixels.foreach_set(page[::-1].ravel()); img.filepath_raw = out; img.file_format = "PNG"; img.save()
