"""Validation renders of the Creta and their overlays on the official views.

    /Applications/Blender.app/Contents/MacOS/Blender -b tools/creta/creta_police.blend -P tools/creta/render.py

Needs the views cropped from the catalog in build/creta/ (ref_front, ref_rear, ref_side).
Writes to build/creta/render/.
"""
import json
import os

import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WORK = os.path.join(ROOT, "build/creta")
OUT = os.path.join(WORK, "render")
PPM = 434.0
NOSE, AXLE_F, AXLE_R, TAIL = -2.181, -1.305, 1.305, 2.149


def load(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1].copy()
    bpy.data.images.remove(img)
    return a


def save(a, path):
    h, w = a.shape[:2]
    img = bpy.data.images.new("o", w, h, alpha=True)
    img.pixels = a[::-1].ravel().astype(np.float32)
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def camera(name, place, aim, size, scale=None, lens=70):
    scene = bpy.context.scene
    cam = bpy.data.cameras.new(name)
    if scale:
        cam.type = "ORTHO"
        cam.ortho_scale = scale
    cam.lens = lens
    eye = bpy.data.objects.new(name, cam)
    scene.collection.objects.link(eye)
    eye.location = place
    eye.rotation_euler = (Vector(aim) - Vector(place)).to_track_quat("-Z", "Y").to_euler()
    scene.camera = eye
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)


def calibrated(view, x_of, y_of, width, height, left, top):
    """The reference resampled to PPM: x_of/y_of give source pixels for metres."""
    src = load(os.path.join(WORK, "ref_%s.png" % view))
    xs = left + (np.arange(width) + 0.5) / PPM
    ys = top - (np.arange(height) + 0.5) / PPM
    cols, rows = x_of(xs), y_of(ys)
    ok = ((cols >= 0) & (cols < src.shape[1]))[None, :] & ((rows >= 0) & (rows < src.shape[0]))[:, None]
    out = src[np.clip(rows, 0, src.shape[0] - 1).astype(int)][:, np.clip(cols, 0, src.shape[1] - 1).astype(int)]
    out = out.copy()
    out[~ok] = 1.0
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "TEXTURE"
    shading.show_backface_culling = False
    shading.show_object_outline = True
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("studio")
    world.color = (0.60, 0.62, 0.66)
    scene.world = world
    for obj in bpy.data.objects:
        if obj.type in ("CAMERA", "LIGHT"):
            bpy.data.objects.remove(obj)

    # Blender's Y is minus Godot's Z, its Z is Godot's Y.
    scene.render.film_transparent = False
    camera("frontal", (0, 12, 0.85), (0, 0, 0.85), (1100, 1000), 2.3)
    camera("traseira", (0, -12, 0.85), (0, 0, 0.85), (1100, 1000), 2.3)
    camera("lateral_esquerda", (-12, 0, 0.85), (0, 0, 0.85), (1600, 720), 4.7)
    camera("lateral_direita", (12, 0, 0.85), (0, 0, 0.85), (1600, 720), 4.7)
    camera("superior", (0, 0, 12), (0, 0.001, 0), (900, 1600), 4.7)
    camera("frente_45", (-5.2, 5.6, 2.3), (0, 0, 0.72), (1600, 1000))
    camera("traseira_45", (5.2, -5.6, 2.4), (0, 0, 0.72), (1600, 1000))

    # Overlays: same scale as the calibrated references, without what they do not have.
    for obj in bpy.data.objects:
        if obj.name.startswith("giroflex"):
            obj.hide_render = True
    scene.render.film_transparent = True
    height = int(1.90 * PPM)
    top = 1.85
    views = {
        "lateral": (calibrated, "side", lambda z: np.interp(z, [NOSE, AXLE_F, AXLE_R, TAIL],
                    [37.0, 398.5, 1557.5, 1906.0], left=-100, right=1e5), lambda y: 723.5 - y * 434.0,
                    -2.35, 4.7, (-12, 0, top - 0.95), (0, 0, top - 0.95)),
        "frontal": (calibrated, "front", lambda x: 459 + x * 465.0, lambda y: 733 - y * 445.0,
                    -1.15, 2.3, (0, 12, top - 0.95), (0, 0, top - 0.95)),
        "traseira": (calibrated, "rear", lambda x: 450 + x * 467.0, lambda y: 752 - y * 455.0,
                     -1.15, 2.3, (0, -12, top - 0.95), (0, 0, top - 0.95)),
    }
    score = {}
    for name, (make, view, x_of, y_of, left, span, place, aim) in views.items():
        width = int(span * PPM)
        camera("sobre_" + name, place, aim, (width, height), max(span, 1.90))
        render = load(os.path.join(OUT, "sobre_%s.png" % name))
        ref = make(view, x_of, y_of, width, height, left, top)
        car = render[:, :, 3] > 0.5
        real = (ref[:, :, :3].min(axis=2) < 0.90) & (ref[:, :, 3] > 0.5)
        # Below 12 cm the catalog has its ground shadow and dimension lines.
        cut = int((top - 0.12) * PPM)
        a, b = car[:cut], real[:cut]
        score[name] = round(float((a & b).sum() / max((a | b).sum(), 1)), 3)
        comp = np.ones((height, width, 4), dtype=np.float32)
        comp[real] = ref[real]
        comp[car, :3] = comp[car, :3] * 0.5 + render[car, :3] * 0.5
        # Red: only in the reference. Blue: only in the model.
        for mask, colour in ((real & ~car, (1, 0.15, 0.15)), (car & ~real, (0.15, 0.35, 1))):
            comp[mask, :3] = comp[mask, :3] * 0.3 + np.array(colour, dtype=np.float32) * 0.7
        save(comp, os.path.join(OUT, "sobreposicao_%s.png" % name))
        os.remove(os.path.join(OUT, "sobre_%s.png" % name))
    with open(os.path.join(WORK, "silhuetas.json"), "w") as f:
        json.dump(score, f)
    print("IOU", score)


main()
