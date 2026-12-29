"""Bake the top faces of the sample in Blender. World X,Z are Blender X,-Y.

The original markings are thousands of small coplanar faces. Keep their shape
and palette in one mipmapped sheet instead of repeating them every 12 metres.
Tile order and padding must match paving.gd.
"""
from pathlib import Path

import bpy
import numpy as np


# Model, left, top, width, depth (metres). The street extends under the curb.
TILES = [
    ("R031", -6, -3, 12, 6),
    ("R032", -3, -6, 9, 9),
    ("R034", -6, -6, 12, 9),
    ("R035", -6, -6, 12, 12),
    ("R063", -6, 3, 12, 2),
    ("R080", -3, -5, 6, 2),
    ("R064", 3, -6, 3, 3),
    ("R065", -5, -6, 11, 11),
]
SIDE = 512
PAD = 16


def bake(code, left, top, width, depth):
    obj, = [obj for obj in bpy.data.objects
            if obj.name.startswith(code + "_") and obj.name.endswith("_LOD0")]
    mesh = obj.data
    palette, = [node.image for node in obj.active_material.node_tree.nodes
                if node.type == "TEX_IMAGE"]
    pixels = np.empty(len(palette.pixels), np.float32)
    palette.pixels.foreach_get(pixels)
    palette_rgb = pixels.reshape(*palette.size[::-1], 4)[:, :, :3]
    points = np.array([(v.co.x, -v.co.y, v.co.z) for v in mesh.vertices])
    points[:, :2] = ((points[:, :2] - (left, top)) / (width, depth)
                     * (SIDE - 2 * PAD) + PAD) * 2 - 0.5
    # Orthographic z-buffer at twice the final resolution. Each face in
    # these eight models samples a single swatch of the original palette.
    size = SIDE * 2
    color = np.zeros((size, size, 3), np.float32)
    height = np.full((size, size), -np.inf)
    uvs = mesh.uv_layers.active.data
    for tri in mesh.loop_triangles:
        if tri.normal.z <= 0:
            continue
        xyz = points[list(tri.vertices)]
        x0, y0 = np.maximum(0, np.ceil(xyz[:, :2].min(0)).astype(int))
        x1, y1 = np.minimum(size, np.floor(xyz[:, :2].max(0)).astype(int)+1)
        if x1 <= x0 or y1 <= y0:
            continue
        a, b, c = xyz
        bx, by, bz = b - a
        cx, cy, cz = c - a
        det = bx * cy - by * cx
        if abs(det) < 1e-10:
            continue
        x = np.arange(x0, x1) - a[0]
        y = np.arange(y0, y1)[:, None] - a[1]
        s = (x * cy - y * cx) / det
        t = (y * bx - x * by) / det
        z = a[2] + s * bz + t * cz
        area = np.s_[y0:y1, x0:x1]
        show = (s >= -1e-6) & (t >= -1e-6) & (s + t <= 1.000001) & (z > height[area])
        u, v = uvs[tri.loops[0]].uv
        height[area][show] = z[show]
        color[area][show] = palette_rgb[int(v*palette.size[1]), int(u*palette.size[0])]

    # Fill space outside the arcs with the base material, and extend the
    # boundaries so that filtering and distant mips do not pick up a border.
    valid = np.isfinite(height)
    if valid.sum() < size**2 * 0.1:
        raise ValueError(f"Missing top faces in {code}")
    color[~valid] = np.median(color[valid], axis=0)
    color = color.reshape(SIDE, 2, SIDE, 2, 3).mean(axis=(1, 3))
    return np.pad(color[PAD:-PAD, PAD:-PAD], ((PAD, PAD), (PAD, PAD), (0, 0)), mode="edge")


tiles = [bake(*tile) for tile in TILES]
linear = np.vstack([np.hstack(tiles[:4]), np.hstack(tiles[4:])])
srgb = np.where(linear <= 0.0031308, 12.92 * linear, 1.055 * linear**(1/2.4) - 0.055)
np.rint(srgb * 255).clip(0, 255).astype(np.uint8).tofile(Path("build/gataki/paving.rgb"))
