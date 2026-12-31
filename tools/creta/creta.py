"""Hyundai Creta 2025/2026 patrol car for TRAMPO, built in Blender.

    /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/creta/creta.py

Geometry is traced on the official side, front and rear views (catalog page 12, kept in
build/creta/, never shipped); the livery follows tools/police/reference.png. Dimensions
are Hyundai's. Writes art/police/creta_police*.glb and tools/creta/creta_police.blend.
Coordinates here are Godot's: metres, X right, Y up, front -Z, origin on the ground
midway between the axles.
"""
import json
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "art/police")
WORK = os.path.join(ROOT, "build/creta")

# ---------------------------------------------------------------- official numbers
LENGTH, WIDTH, HEIGHT, HEIGHT_RAILS = 4.330, 1.790, 1.620, 1.635
WHEELBASE, TRACK_F, TRACK_R, CLEARANCE = 2.610, 1.560, 1.564, 0.190
TYRE_R, TYRE_W, RIM_R, RIM_W = 0.3449, 0.215, 0.4318 / 2, 0.1651
APPROACH, DEPARTURE = 19.9, 30.3
AXLE_F, AXLE_R = -WHEELBASE / 2, WHEELBASE / 2
# ---------------------------------------------------------------- estimated
# The catalog's side view splits the 1.720 m of overhang this way (measured).
NOSE, TAIL = -2.181, 2.149

PX_Z = [37.0, 398.5, 1557.5, 1906.0]
PX_ZM = [NOSE, AXLE_F, AXLE_R, TAIL]
GROUND, PY = 723.5, 434.0


def S(px, py):
    """A point of the calibrated side view: (z, y)."""
    return float(np.interp(px, PX_Z, PX_ZM)), (GROUND - py) / PY


def line(*pts):
    return [S(*p) for p in pts]


def pchip(curve, x):
    """Monotone cubic through (x, y) points: smooth and without overshoot."""
    xs = np.array([p[0] for p in curve])
    ys = np.array([p[1] for p in curve])
    if x <= xs[0]:
        return float(ys[0])
    if x >= xs[-1]:
        return float(ys[-1])
    h = np.diff(xs)
    d = np.diff(ys) / h
    m = np.zeros_like(ys)
    m[0], m[-1] = d[0], d[-1]
    for i in range(1, len(xs) - 1):
        if d[i - 1] * d[i] > 0:
            a, b = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (a + b) / (a / d[i - 1] + b / d[i])
    i = int(np.searchsorted(xs, x) - 1)
    t = (x - xs[i]) / h[i]
    return float((2 * t**3 - 3 * t**2 + 1) * ys[i] + (t**3 - 2 * t**2 + t) * h[i] * m[i]
                 + (-2 * t**3 + 3 * t**2) * ys[i + 1] + (t**3 - t**2) * h[i] * m[i + 1])


# ---------------------------------------------------------------- guide curves
TOP = [(NOSE, 0.93), S(60, 318), S(100, 291), S(160, 272), S(260, 257), S(350, 245), S(450, 234), S(535, 222),
       S(620, 165), S(700, 108), S(780, 62), S(860, 38), S(950, 25), (S(1100, 0)[0], HEIGHT), S(1300, 22),
       S(1450, 33), S(1560, 52), S(1660, 72), S(1720, 110), S(1780, 180), S(1830, 232), S(1885, 252),
       (TAIL, S(0, 262)[1])]
BELT = [(NOSE, 0.86), S(100, 318), S(260, 285), S(540, 250), S(600, 243), S(750, 236), S(900, 229), S(1100, 221),
        S(1300, 214), S(1430, 202), S(1560, 185), S(1700, 190), S(1830, 245), (TAIL, 1.04)]
# Half widths in plan (estimated between the official 1.790 m and the front and rear views).
WIDE = [(NOSE, 0.775), (-2.10, 0.825), (-1.95, 0.860), (-1.65, 0.878), (AXLE_F, 0.883), (-0.75, 0.866),
        (0.0, 0.862), (0.75, 0.870), (AXLE_R, 0.883), (1.70, 0.872), (1.95, 0.835), (TAIL, 0.750)]
ROOF_W = [(NOSE, 0.66), (-1.6, 0.70), S(540, 0)[:1] + (0.715,), S(700, 0)[:1] + (0.650,),
          S(880, 0)[:1] + (0.585,), (0.4, 0.580), (1.2, 0.565), (1.7, 0.590), (TAIL, 0.620)]
# The lower edge of the body between the arches and under the two overhangs.
SILL = [(NOSE, 0.335), S(110, 590), S(215, 605), S(300, 612), S(600, 608), S(1350, 605), S(1700, 600),
        S(1800, 582), S(1870, 540), (TAIL, 0.50)]
ARCH_IN = [line((251, 600), (253, 556), (272, 480), (326, 439), (401, 424), (476, 439), (527, 484), (551, 550),
                (556, 604)),
           line((1444, 604), (1446, 525), (1480, 462), (1555, 425), (1630, 441), (1680, 489), (1700, 551),
                (1703, 603))]
ARCH_OUT = [line((203, 590), (207, 520), (232, 442), (298, 384), (401, 362), (503, 384), (567, 460), (590, 550),
                 (596, 600)),
            line((1397, 600), (1401, 520), (1440, 436), (1505, 385), (1600, 372), (1690, 388), (1752, 436),
                 (1786, 505), (1800, 590))]
# Nose and tail seen from the side: (y, z) of the foremost and rearmost surface.
NOSE_LINE = [(0.20, -2.10), (0.34, -2.135), (0.45, -2.165), (0.62, -2.168), (0.76, -2.160), (0.86, -2.150),
             (0.93, -2.115), (1.05, -2.02)]
TAIL_LINE = [(0.30, 2.04), (0.50, 2.09), (0.62, 2.125), (0.75, 2.118), (0.90, 2.130), (1.00, 2.134),
             (1.10, 2.10), (1.20, 2.04), (1.70, 1.85)]

COWL, HEADER = S(545, 0)[0], S(880, 0)[0]
BACKLIGHT0, BACKLIGHT1 = S(1700, 0)[0], S(1830, 0)[0]


def top_y(z):
    return pchip(TOP, z)


def arch_y(z, table):
    for arch in table:
        if arch[0][0] <= z <= arch[-1][0]:
            return pchip(arch, z)
    return 0.0


def low_y(z):
    return max(pchip(SILL, z), arch_y(z, ARCH_IN))


def controls(z):
    """Thirteen points of one half of a cross section, bottom centre to top centre."""
    w = pchip(WIDE, z)
    low, top = low_y(z), top_y(z)
    belt = max(min(pchip(BELT, z), top - 0.055), low + 0.08)
    tall = belt - low
    edge_x = min(pchip(ROOF_W, z), w * 0.90)
    edge_y = max(top - 0.050, belt + 0.018)
    return [(0.0, low), (w * 0.70, low), (w * 0.935, low + min(0.012, tall * 0.05)),
            (w * 0.970, low + min(0.085, tall * 0.2)), (w * 0.975, low + tall * 0.45),
            (w, low + tall * 0.70), (w * 0.978, low + tall * 0.88), (w * 0.940, belt),
            (edge_x + (w * 0.940 - edge_x) * 0.55, belt + (edge_y - belt) * 0.5), (edge_x, edge_y),
            (edge_x * 0.88, max(top - 0.018, belt + 0.030)), (edge_x * 0.52, max(top - 0.004, belt + 0.040)),
            (0.0, max(top, belt + 0.045))]


class Detail:
    def __init__(self, level):
        self.level = level
        self.stations = [16, 13, 9][level]
        self.cols = [[1, 1, 1, 2, 2, 2, 1, 1, 1, 1, 1, 2], [1, 1, 0, 1, 0, 1, 1, 1, 0, 1, 0, 1],
                     [1, 1, 0, 0, 1, 0, 1, 1, 0, 1, 0, 1]][level]
        self.round = [20, 11, 6][level]


def section(z, d):
    pts = controls(z)
    out, seg = [pts[0]], [0]
    i = 0
    while i < 12:
        j = i + 1
        while d.cols[j - 1] == 0 and j < 12:
            j += 1
        n = max(d.cols[i], 1)
        for k in range(1, n + 1):
            t = k / n
            a, b = pts[i], pts[j]
            # A soft bulge along the flanks and the roof, straight elsewhere.
            p0, p3 = pts[max(i - 1, 0)], pts[min(j + 1, 12)]
            if i in (4, 6, 9, 10, 11) and n > 1:
                q = [0.5 * (2 * a[c] + (-p0[c] + b[c]) * t + (2 * p0[c] - 5 * a[c] + 4 * b[c] - p3[c]) * t * t
                            + (-p0[c] + 3 * a[c] - 3 * b[c] + p3[c]) * t ** 3) for c in (0, 1)]
                out.append((max(q[0], 0.0), q[1]))
            else:
                out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
            seg.append(i)
        i = j
    return out, seg


# The finished skin, for the raised parts to sit on.
SKIN = {}


def side_x(z, y):
    """How far out the flank is at that height."""
    if "tree" in SKIN:
        # Just below an edge of the skin, take the flank a little higher up.
        for lift in (0.0, 0.015, 0.04, 0.08, 0.13):
            hit = SKIN["tree"].ray_cast(Vector((3.0, y + lift, z)), Vector((-1.0, 0.0, 0.0)))[0]
            if hit and hit.x > 0.6:
                return hit.x
    pts = controls(z)[2:10]
    y = min(max(y, pts[0][1]), pts[-1][1])
    return float(np.interp(y, [p[1] for p in pts], [p[0] for p in pts]))


def recede(x):
    """The two ends are round seen from above: the corners stand back."""
    return 0.125 * min(abs(x) / 0.80, 1.0) ** 4


def end_z(x, y, back):
    if "tree" in SKIN:
        way = 1.0 if back else -1.0
        # A ray that slips past a rounded corner takes the nearest point inwards.
        for shrink, lift in ((1, 0), (0.96, 0), (0.96, 0.04), (0.9, 0.06), (0.8, 0.08)):
            hit = SKIN["tree"].ray_cast(Vector((x * shrink, y + lift, way * 4.0)), Vector((0.0, 0.0, -way)))[0]
            if hit and hit.z * way > 1.8:
                return hit.z
    zs = float(np.interp(y, [p[0] for p in (TAIL_LINE if back else NOSE_LINE)],
                         [p[1] for p in (TAIL_LINE if back else NOSE_LINE)]))
    return zs - recede(x) if back else zs + recede(x)


def warp(x, y, z):
    """Bends the last 35 cm of each end onto the nose and tail lines."""
    if z < NOSE + 0.35:
        t = (NOSE + 0.35 - z) / 0.35
        z += t * t * (end_z(x, y, False) - NOSE)
    elif z > TAIL - 0.35:
        t = (z - (TAIL - 0.35)) / 0.35
        z -= t * t * (TAIL - end_z(x, y, True))
    return z


# ---------------------------------------------------------------- colours
PALETTE = {"white": (236, 238, 241), "graphite": (74, 78, 88), "dark": (42, 44, 52), "black": (16, 17, 20),
           "red": (214, 30, 38), "silver": (186, 191, 198), "gun": (92, 96, 104), "tyre": (30, 31, 34),
           "lamp": (248, 250, 255), "tail": (232, 24, 30), "seat": (48, 50, 58), "amber": (255, 170, 20),
           "chrome": (214, 218, 224), "lens": (120, 140, 160)}
KEYS = list(PALETTE)
MATS = {}


ATLAS = 2048
# Regions of the painted atlas: (left, top, pixels per metre, u from, u to, v from, v to).
REGIONS = {"left": (0, 0, 420, -2.20, 2.20, 0.0, 1.80), "right": (0, 756, 420, -2.20, 2.20, 0.0, 1.80),
           "top": (0, 1512, 200, -2.20, 2.20, -0.92, 0.92), "front": (880, 1512, 260, -0.95, 0.95, 0.10, 1.25),
           "rear": (1374, 1512, 260, -0.95, 0.95, 0.10, 1.25)}
SWATCH_Y = 1900


def pixel(region, u, v):
    left, top, k, u0, u1, v0, v1 = REGIONS[region]
    return left + (min(max(u, u0), u1) - u0) * k, top + (v1 - min(max(v, v0), v1)) * k


def paint_atlas():
    """Draws the livery flat, in its own scene, and renders it to the atlas."""
    scene = bpy.data.scenes.new("paint")
    mats = {}
    layer = [0]

    def mat(colour):
        if colour not in mats:
            m = bpy.data.materials.new("flat_" + colour)
            m.diffuse_color = (*[((c / 255.0 + 0.055) / 1.055) ** 2.4 for c in PALETTE[colour]], 1.0)
            mats[colour] = m
        return mats[colour]

    def poly(pts, colour):
        """A flat polygon in atlas pixels, over everything drawn before."""
        layer[0] += 1
        me = bpy.data.meshes.new("p")
        me.from_pydata([(x, ATLAS - y, layer[0] * 0.01) for x, y in pts], [], [list(range(len(pts)))])
        me.materials.append(mat(colour))
        scene.collection.objects.link(bpy.data.objects.new("p", me))

    def on(region, pts, colour):
        poly([pixel(region, u, v) for u, v in pts], colour)

    def box(region, u0, v0, u1, v1, colour):
        on(region, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)], colour)

    def stroke(region, pts, wide, colour):
        for a, b in zip(pts, pts[1:]):
            a, b = np.array(a), np.array(b)
            t = (b - a) / (np.linalg.norm(b - a) or 1)
            n = np.array((-t[1], t[0])) * wide / 2
            a, b = a - t * wide * 0.2, b + t * wide * 0.2
            on(region, [a + n, b + n, b - n, a - n], colour)

    def text(region, u, v, height, colour, shear=0.22):
        curve = bpy.data.curves.new("t", "FONT")
        curve.body = "POLÍCIA"
        curve.align_x = "CENTER"
        curve.offset = 0.024 * height / 0.72 * REGIONS[region][2]
        curve.shear = shear
        k = REGIONS[region][2]
        curve.size = height / 0.72 * k
        obj = bpy.data.objects.new("t", curve)
        x, y = pixel(region, u, v)
        layer[0] += 1
        obj.location = (x, ATLAS - y, layer[0] * 0.01)
        curve.materials.append(mat(colour))
        scene.collection.objects.link(obj)

    poly([(0, 0), (ATLAS, 0), (ATLAS, ATLAS), (0, ATLAS)], "graphite")
    zs = np.linspace(-2.20, STRIPE_END, 160)

    def along(off):
        out = []
        for z in zs:
            slope = (stripe_y(z + 0.01) - stripe_y(z - 0.01)) / 0.02
            k = math.sqrt(1 + slope * slope)
            out.append((float(z - off * slope / k), float(stripe_y(z) + off / k)))
        return out

    for side in ("left", "right"):
        # Seen from the right the nose is on the right: u runs backwards.
        way = 1 if side == "left" else -1

        def f(pts):
            return [(way * z, y) for z, y in pts]

        upper = along(0.0)
        on(side, f(upper + [(STRIPE_END, 1.80), (-2.20, 1.80)]), "white")
        for off, colour in ((RED + PIPING, "white"), (RED, "red")):
            on(side, f(along(off) + along(-off)[::-1]), colour)
        # Roof above the windows: graphite, with the white edge and its red dash.
        roof = [(z, top_y(z) - 0.11) for z in np.linspace(HEADER - 0.25, BACKLIGHT0, 40)]
        on(side, f(roof + [(BACKLIGHT0, 1.80), (HEADER - 0.25, 1.80)]), "dark")
        edge = [(z, top_y(z) - 0.085) for z in np.linspace(HEADER - 0.25, 0.78, 24)]
        stroke(side, f(edge), 0.05, "white")
        on(side, f([(0.30, 1.44), (0.44, 1.44), (0.62, 1.66), (0.48, 1.66)]), "red")
        # Pillars and window surrounds, then the chrome line under them.
        on(side, f(DLO_ALL), "black")
        stroke(side, f(line((612, 246), (750, 243), (900, 235), (1100, 227), (1300, 221), (1430, 211),
                            (1540, 190))), 0.014, "chrome")
        # Shut lines.
        for pts in (line((600, 250), (592, 330), (598, 430), (604, 560)), line((1076, 228), (1072, 562)),
                    line((1482, 205), (1508, 300), (1486, 392), (1430, 432), (1394, 500), (1384, 562)),
                    line((600, 560), (1380, 560))):
            stroke(side, f(pts), 0.009, "black")
        if side == "right":
            stroke(side, f([S(1628 + 37 * math.cos(a), 292 + 37 * math.sin(a))
                            for a in np.linspace(0, math.tau, 25)]), 0.009, "black")
        box(side, -2.2, 0.0, 2.2, 0.385, "black")
        for outer in ARCH_OUT:
            on(side, f([(z, y) for z, y in outer]), "black")
        text(side, way * S(1010, 0)[0], 0.455, 0.175, "white")

    # From above: white hood with two red lines, graphite roof with white edges.
    box("top", -2.2, -0.92, COWL + 0.45, 0.92, "white")
    for x in (-1, 1):
        stroke("top", [(z, x * (0.50 + 0.10 * (z - NOSE))) for z in np.linspace(NOSE, COWL, 20)], 0.075, "red")
        stroke("top", [(COWL, x * 0.66), (HEADER, x * 0.57)], 0.07, "black")
        box("top", HEADER, x * 0.44, 0.75, x * 0.60, "white")
        on("top", [(0.30, x * 0.44), (0.44, x * 0.44), (0.52, x * 0.62), (0.38, x * 0.62)], "red")
    box("top", COWL - 0.015, -0.74, COWL + 0.075, 0.74, "black")
    for x in (-0.46, -0.20, 0.20, 0.46):
        stroke("top", [(HEADER + 0.12, x), (BACKLIGHT0 - 0.25, x)], 0.022, "black")
    box("top", BACKLIGHT0, -0.92, 2.2, 0.92, "graphite")

    # Nose.
    box("front", -0.95, 0.10, 0.95, 1.25, "white")
    for x in (-1, 1):
        on("front", [(x * 0.56, 0.55), (x * 0.68, 0.55), (x * 0.68, 0.80), (x * 0.56, 0.80)], "red")
        on("front", [(x * 0.74, 0.10), (x * 0.95, 0.10), (x * 0.95, 0.90), (x * 0.74, 0.62)], "graphite")
    box("front", -0.50, 0.50, 0.50, 0.84, "black")
    box("front", -0.95, 0.10, 0.95, 0.50, "black")
    # Tail.
    box("rear", -0.95, 0.10, 0.95, 0.56, "black")
    for x in (-0.63, 0.63):
        stroke("rear", [(x, 0.62), (x * 0.96, 1.20)], 0.008, "black")
    stroke("rear", [(-0.62, 0.62), (0.62, 0.62)], 0.008, "black")
    text("rear", 0.0, 0.79, 0.13, "white")

    for i, k in enumerate(KEYS):
        poly([(64 * i, SWATCH_Y), (64 * i + 64, SWATCH_Y), (64 * i + 64, SWATCH_Y + 64), (64 * i, SWATCH_Y + 64)],
             k)

    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    cam.ortho_scale = ATLAS
    cam.clip_end = 2000
    eye = bpy.data.objects.new("c", cam)
    eye.location = (ATLAS / 2, ATLAS / 2, 1000)
    scene.collection.objects.link(eye)
    scene.camera = eye
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "FLAT"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.render_aa = "16"
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = scene.render.resolution_y = ATLAS
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = os.path.join(OUT, "creta_atlas.png")
    bpy.ops.render.render(write_still=True, scene=scene.name)
    for obj in list(scene.collection.objects):
        bpy.data.objects.remove(obj)
    bpy.data.scenes.remove(scene)


def materials():
    image = bpy.data.images.load(os.path.join(OUT, "creta_atlas.png"))
    image.name = "creta_atlas"
    image.pack()

    def make(name, rough, colour=None, alpha=1.0, glow=None):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Roughness"].default_value = rough
        if colour is None:
            tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
            tex.image = image
            mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        else:
            lin = [(c / 255.0) ** 2.2 for c in colour]
            bsdf.inputs["Base Color"].default_value = (*lin, 1.0)
            if glow:
                bsdf.inputs["Emission Color"].default_value = (*lin, 1.0)
                bsdf.inputs["Emission Strength"].default_value = glow
        if alpha < 1.0:
            bsdf.inputs["Alpha"].default_value = alpha
            mat.surface_render_method = "BLENDED"
        mat.diffuse_color = (*[(c / 255.0) ** 2.2 for c in (colour or (200, 200, 200))], alpha)
        return mat

    MATS["paint"] = make("creta_paint", 0.36)
    MATS["glass"] = make("creta_glass", 0.08, (44, 66, 88), alpha=0.88)
    MATS["siren_red"] = make("creta_siren_red", 0.3, (255, 36, 40), glow=1.4)
    MATS["siren_blue"] = make("creta_siren_blue", 0.3, (30, 96, 255), glow=1.4)


def uvs_for(colour, pts, normal):
    """Where a face lies on the atlas: flat colours on their swatch, paint projected."""
    if colour != "proj":
        x = 64 * KEYS.index(colour) + 32
        # A little area, so that no face has a degenerate UV.
        return [((x + 20 * math.cos(math.tau * i / len(pts))) / ATLAS,
                 1.0 - (SWATCH_Y + 32 + 20 * math.sin(math.tau * i / len(pts))) / ATLAS) for i in range(len(pts))]
    nx, ny, nz = normal
    mz = sum(p[2] for p in pts) / len(pts)
    my = sum(p[1] for p in pts) / len(pts)
    if nz < -0.55 and mz < -1.85 and my < 0.99:
        region, f = "front", lambda p: (p[0], p[1])
    elif nz > 0.45 and mz > 1.75 and my < 1.20:
        region, f = "rear", lambda p: (p[0], p[1])
    elif abs(nx) > 0.62 or (abs(nx) > abs(ny) and abs(nx) > abs(nz)):
        region, way = ("left", 1) if nx < 0 else ("right", -1)
        f = lambda p: (way * p[2], p[1])
    else:
        region, f = "top", lambda p: (p[2], p[0])
    out = []
    for p in pts:
        x, y = pixel(region, *f(p))
        out.append((x / ATLAS, 1.0 - y / ATLAS))
    return out


class Part:
    """Faces gathered in Godot coordinates, each with a colour or a material of its own."""

    def __init__(self):
        self.points, self.faces, self.skins, self.seen = [], [], [], {}

    def vert(self, p):
        key = (round(float(p[0]), 4), round(float(p[1]), 4), round(float(p[2]), 4))
        if key not in self.seen:
            self.seen[key] = len(self.points)
            self.points.append(key)
        return self.seen[key]

    def face(self, pts, colour, out=None, mat="paint"):
        ids = []
        for p in pts:
            i = self.vert(p)
            if i not in ids:
                ids.append(i)
        if len(ids) < 3:
            return
        v = [Vector(self.points[i]) for i in ids]
        n = Vector((0, 0, 0))
        for i in range(len(v)):
            n += v[i].cross(v[(i + 1) % len(v)])
        if n.length < 1e-8:
            return
        if out is not None and n.dot(Vector(out)) < 0:
            ids = ids[::-1]
        self.faces.append(ids)
        self.skins.append((colour, mat))

    def slab(self, ring, deep, colour, mat="paint", rim=None):
        """A raised part: the face `ring` and walls going back by `deep` (a vector)."""
        mid = [sum(p[i] for p in ring) / len(ring) for i in range(3)]
        out = [-deep[0], -deep[1], -deep[2]]
        for i in range(len(ring)):
            a, b = ring[i], ring[(i + 1) % len(ring)]
            self.face([mid, a, b], colour, out, mat)
            wall = [a, b, [b[k] + deep[k] for k in range(3)], [a[k] + deep[k] for k in range(3)]]
            self.face(wall, rim or colour, [(a[k] + b[k]) / 2 - mid[k] for k in range(3)], mat)

    def box(self, c, size, colour, chamfer=0.0, mat="paint"):
        cx, cy, cz = c
        hx, hy, hz = (s / 2 for s in size)
        rings = []
        for y, sh in [(cy - hy, 0.0), (cy + hy - chamfer, 0.0), (cy + hy, chamfer)]:
            x, z = hx - sh, hz - sh
            rings.append([(cx - x, y, cz - z), (cx + x, y, cz - z), (cx + x, y, cz + z), (cx - x, y, cz + z)])
        for lo, hi in zip(rings, rings[1:]):
            for i in range(4):
                j = (i + 1) % 4
                away = ((lo[i][0] + lo[j][0]) / 2 - cx, 0.0001, (lo[i][2] + lo[j][2]) / 2 - cz)
                self.face([lo[i], lo[j], hi[j], hi[i]], colour, away, mat)
        self.face(rings[-1], colour, (0, 1, 0), mat)
        self.face(rings[0], colour, (0, -1, 0), mat)

    def object(self, name, parent=None, at=(0, 0, 0), smooth=True):
        mesh = bpy.data.meshes.new(name)
        ax, ay, az = at
        mesh.from_pydata([(x - ax, -(z - az), y - ay) for x, y, z in self.points], [], self.faces)
        used = []
        for _, mat in self.skins:
            if mat not in used:
                used.append(mat)
        for mat in used:
            mesh.materials.append(MATS[mat])
        uvs = mesh.uv_layers.new(name="UVMap")
        for poly, (colour, mat) in zip(mesh.polygons, self.skins):
            poly.material_index = used.index(mat)
            poly.use_smooth = smooth
            pts = [self.points[i] for i in self.faces[poly.index]]
            n = Vector((0, 0, 0))
            for i in range(len(pts)):
                n += Vector(pts[i]).cross(Vector(pts[(i + 1) % len(pts)]))
            n.normalize()
            coords = uvs_for(colour if mat == "paint" else "black", pts, n)
            for loop, uv in zip(poly.loop_indices, coords):
                uvs.data[loop].uv = uv
        if smooth:
            mesh.set_sharp_from_angle(angle=math.radians(33))
        mesh.update()
        # Every closed piece faces outwards, so the game does not cull any of it.
        if name != "vidros":
            tidy = bmesh.new()
            tidy.from_mesh(mesh)
            bmesh.ops.recalc_face_normals(tidy, faces=tidy.faces)
            tidy.to_mesh(mesh)
            tidy.free()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        if parent:
            obj.parent = parent
        obj.location = (ax, -az, ay)
        return obj


def empty(name, parent=None, at=(0, 0, 0)):
    obj = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(obj)
    if parent:
        obj.parent = parent
    obj.location = (at[0], -at[2], at[1])
    return obj


# ---------------------------------------------------------------- side view regions
def inside(poly, z, y):
    hit = False
    for i in range(len(poly)):
        (a, b), (c, d) = poly[i], poly[(i + 1) % len(poly)]
        if (b > y) != (d > y) and z < a + (y - b) / (d - b) * (c - a):
            hit = not hit
    return hit


DLO_FRONT = line((612, 240), (640, 208), (700, 150), (800, 88), (870, 66), (1000, 57), (1094, 60), (1092, 224),
                 (900, 231), (750, 239))
DLO_REAR = line((1140, 224), (1143, 61), (1300, 68), (1396, 82), (1398, 214), (1300, 217))
DLO_QUARTER = line((1420, 212), (1418, 86), (1480, 108), (1530, 150), (1548, 182), (1490, 200))
# Black pillars between and around the panes.
DLO_ALL = line((590, 246), (690, 148), (795, 76), (870, 52), (1000, 44), (1150, 47), (1330, 58), (1445, 90),
               (1545, 150), (1575, 188), (1490, 214), (1300, 228), (900, 243), (700, 252))
DOOR_FRONT = line((600, 250), (592, 330), (598, 430), (604, 570), (1072, 570), (1076, 230), (1100, 40),
                  (880, 40), (690, 140))
DOOR_REAR = line((1076, 230), (1072, 570), (1380, 570), (1392, 500), (1430, 430), (1488, 390), (1508, 300),
                 (1480, 205), (1425, 45), (1100, 40))


def stripe_y(z):
    """The red swoosh of the livery: its centre height along the side."""
    return pchip([(-2.18, 0.60), (-2.00, 0.72), (-1.75, 0.88), (-1.30, 0.955), (-0.85, 0.90), (-0.45, 0.76),
                  (0.0, 0.70), (0.35, 0.735), (0.60, 0.86), (0.74, 1.04), (0.82, 1.20), (0.90, 1.45)], z)


STRIPE_END = 0.90
RED, PIPING = 0.047, 0.016


def livery(x, y, z):
    """Paint of the flanks and the hood."""
    if z > STRIPE_END:
        return "graphite"
    d = y - stripe_y(z)
    # The stripe turns upright at the rear door: measure across it.
    slope = (stripe_y(z + 0.01) - stripe_y(z - 0.01)) / 0.02
    d /= math.sqrt(1 + slope * slope)
    if abs(d) < RED:
        return "red"
    if abs(d) < RED + PIPING:
        return "white"
    return "white" if d > 0 else "graphite"


# ---------------------------------------------------------------- body
def stations(d):
    zs = list(np.linspace(NOSE, TAIL, d.stations))
    zs += [COWL, HEADER, BACKLIGHT0, BACKLIGHT1, NOSE + 0.05, TAIL - 0.05]
    for arch in ARCH_IN:
        zs += [arch[0][0] - 0.004, arch[0][0] + 0.004, arch[-1][0] - 0.004, arch[-1][0] + 0.004]
    out = []
    for z in sorted(zs):
        if not out or z - out[-1] > (0.006 if d.level == 0 else 0.03):
            out.append(float(z))
    out[-1] = TAIL
    return out


def cut(bm, a, b):
    """Splits the side faces along the segment a-b of the side view, for crisp borders."""
    az, ay = a
    bz, by = b
    dz, dy = bz - az, by - ay
    if dz * dz + dy * dy < 1e-6:
        return
    pick = []
    for f in bm.faces:
        if abs(f.calc_center_median().x) < 0.45:
            continue
        zz = [v.co.z for v in f.verts]
        yy = [v.co.y for v in f.verts]
        if max(zz) < min(az, bz) - 0.001 or min(zz) > max(az, bz) + 0.001:
            continue
        if max(yy) < min(ay, by) - 0.001 or min(yy) > max(ay, by) + 0.001:
            continue
        side = [(v.co.z - az) * dy - (v.co.y - ay) * dz for v in f.verts]
        if min(side) < -1e-7 and max(side) > 1e-7:
            pick.append(f)
    if not pick:
        return
    geom = list(pick) + list({e for f in pick for e in f.edges}) + list({v for f in pick for v in f.verts})
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, ay, az), plane_no=(0, -dz, dy), dist=1e-4)


# Which of the thirteen points of a section make the cage, and how sharp each line stays.
CAGE = [[0, 1, 2, 3, 5, 7, 9, 10, 12], [0, 1, 3, 5, 7, 9, 10, 12], [0, 1, 3, 5, 7, 9, 12]]
CREASE = {1: 0.8, 2: 0.6, 3: 0.2, 5: 0.35, 7: 0.75, 9: 0.55}


def cage(d):
    """The skin as few quads: what subdivision turns into the smooth body."""
    keys = [NOSE, NOSE + 0.07, TAIL - 0.07, TAIL, COWL, HEADER, BACKLIGHT0]
    for arch in ARCH_IN:
        keys += [arch[0][0] - 0.02, arch[0][0] + 0.07, (arch[0][0] + arch[-1][0]) / 2, arch[-1][0] - 0.07,
                 arch[-1][0] + 0.02]
    zs = []
    for z in keys[:4] + keys[4:] + list(np.linspace(NOSE, TAIL, d.stations)):
        if all(abs(z - other) > (0.075 if d.level < 2 else 0.30) for other in zs):
            zs.append(float(z))
    zs.sort()
    picks = CAGE[d.level]
    bm = bmesh.new()
    col = bm.faces.layers.int.new("col")
    crease = bm.edges.layers.float.new("crease_edge")
    grid = {}
    for i, z in enumerate(zs):
        pts = controls(z)
        for k in picks:
            x, y = pts[k]
            for sign in (1, -1):
                p = (round(x * sign, 4), round(y, 4), round(warp(x * sign, y, z), 4))
                if x == 0 and sign < 0:
                    grid[(i, k, sign)] = grid[(i, k, 1)]
                else:
                    grid[(i, k, sign)] = bm.verts.new(p)

    def quad(vs, column):
        vs = [v for n, v in enumerate(vs) if v not in vs[:n]]
        if len(vs) >= 3 and bm.faces.get(vs) is None:
            f = bm.faces.new(vs)
            f[col] = column
            return f

    for sign in (1, -1):
        for i in range(len(zs) - 1):
            for a, b in zip(picks, picks[1:]):
                vs = [grid[(i, a, sign)], grid[(i + 1, a, sign)], grid[(i + 1, b, sign)], grid[(i, b, sign)]]
                quad(vs[::-1] if sign > 0 else vs, b - 1)
    # The two ends: strips from one side to the other.
    for i, back in ((0, False), (len(zs) - 1, True)):
        for a, b in zip(picks, picks[1:]):
            vs = [grid[(i, a, -1)], grid[(i, a, 1)], grid[(i, b, 1)], grid[(i, b, -1)]]
            quad(vs if back else vs[::-1], 100)
    bm.edges.ensure_lookup_table()
    for sign in (1, -1):
        for k, value in CREASE.items():
            if k not in picks:
                continue
            for i in range(len(zs) - 1):
                e = bm.edges.get((grid[(i, k, sign)], grid[(i + 1, k, sign)]))
                if e:
                    e[crease] = value
    for i in (0, len(zs) - 1):
        for sign in (1, -1):
            for a, b in zip(picks, picks[1:]):
                e = bm.edges.get((grid[(i, a, sign)], grid[(i, b, sign)]))
                if e:
                    e[crease] = max(e[crease], 0.45)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def subdivided(bm, levels):
    me = bpy.data.meshes.new("cage")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("cage", me)
    bpy.context.collection.objects.link(obj)
    if levels:
        mod = obj.modifiers.new("smooth", "SUBSURF")
        mod.levels = mod.render_levels = levels
    bpy.context.view_layer.update()
    made = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(obj)
    out = bmesh.new()
    out.from_mesh(made)
    return out


def shell(d):
    """The smooth skin, fitted to the official box and split into the panels of the car."""
    SKIN.clear()
    bm = subdivided(cage(d), [2, 1, 0][d.level])
    col = bm.faces.layers.int.get("col")
    # Subdivision draws the surface inwards: stretch it back to the official sizes.
    widest = max(abs(v.co.x) for v in bm.verts)
    highest = max(v.co.y for v in bm.verts)
    first, last = min(v.co.z for v in bm.verts), max(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.x *= (WIDTH / 2 - 0.012) / widest
        if v.co.y > 0.9:
            v.co.y = 0.9 + (v.co.y - 0.9) * (HEIGHT - 0.9) / (highest - 0.9)
        v.co.z = NOSE + 0.004 + (v.co.z - first) * (TAIL - NOSE - 0.008) / (last - first)
    # The wheel openings, clean on their curve.
    for v in bm.verts:
        low = arch_y(v.co.z, ARCH_IN)
        if low and v.co.y < low and abs(v.co.x) > 0.3:
            v.co.y = low
    bm.normal_update()
    SKIN["tree"] = BVHTree.FromBMesh(bm)
    if d.level < 2:
        for poly in (DLO_FRONT, DLO_REAR, DLO_QUARTER):
            for i in range(len(poly)):
                cut(bm, poly[i], poly[(i + 1) % len(poly)])
        if d.level == 0:
            for poly in (DOOR_FRONT, DOOR_REAR):
                for i in range(len(poly)):
                    cut(bm, poly[i], poly[(i + 1) % len(poly)])
    bm.normal_update()

    parts = {}

    def part(name):
        return parts.setdefault(name, Part())

    for f in bm.faces:
        c = f.calc_center_median()
        x, y, z = c.x, c.y, c.z
        nrm = f.normal
        k = f[col]
        side = "e" if x < 0 else "d"
        name, colour, mat = "carroceria", "proj", "paint"
        if nrm.y < -0.6:
            colour = "black"
        elif k == 100 and z < 0:
            name = "para_choque_dianteiro" if y < 0.90 else "capo"
        elif k == 100:
            name = "para_choque_traseiro" if y < 0.62 else ("porta_malas" if abs(x) < 0.62 else "carroceria")
        else:
            panes = inside(DLO_FRONT, z, y) or inside(DLO_REAR, z, y) or inside(DLO_QUARTER, z, y)
            if panes and abs(nrm.x) > 0.5:
                name, mat, colour = "vidros", "glass", "black"
            elif COWL + 0.07 < z < HEADER and k >= 9 and nrm.y > 0.3:
                name, mat, colour = "vidros", "glass", "black"
            elif BACKLIGHT0 - 0.02 < z < BACKLIGHT1 + 0.02 and k >= 9 and y > 1.20:
                name, mat, colour = "vidros", "glass", "black"
            elif d.level == 0 and abs(nrm.x) > 0.5 and inside(DOOR_FRONT, z, y):
                name = "porta_dianteira_" + side
            elif d.level == 0 and abs(nrm.x) > 0.5 and inside(DOOR_REAR, z, y):
                name = "porta_traseira_" + side
            elif z < COWL and k >= 7:
                name = "capo"
            elif z < -1.80 and y < 0.80:
                name = "para_choque_dianteiro"
            elif z > 1.72 and y < 0.68:
                name = "para_choque_traseiro"
            elif z > BACKLIGHT1 and k >= 9 and y < 1.2:
                name = "porta_malas"
        pts = [tuple(v.co) for v in f.verts]
        if mat == "glass":
            pts = [(px - nrm.x * 0.006, py - nrm.y * 0.006, pz - nrm.z * 0.006) for px, py, pz in pts]
        part(name).face(pts, colour, tuple(nrm), mat)
    bm.free()
    return parts


# ---------------------------------------------------------------- details
def ribbon(part, pts, wide, proud, colour, sign, mat="paint"):
    """A thin raised line on a flank along (z, y) points."""
    dense = []
    for a, b in zip(pts, pts[1:]):
        a, b = np.array(a), np.array(b)
        steps = max(1, int(np.linalg.norm(b - a) / 0.07))
        dense += [a + (b - a) * k / steps for k in range(steps)]
    dense.append(np.array(pts[-1]))
    edge = []
    for i, p in enumerate(dense):
        t = dense[min(i + 1, len(dense) - 1)] - dense[max(i - 1, 0)]
        t = t / (np.linalg.norm(t) or 1)
        n = np.array((-t[1], t[0])) * wide / 2
        edge.append((p + n, p - n))

    def lift(q, extra):
        z, y = float(q[0]), float(q[1])
        return (sign * (side_x(z, y) + extra), y, z)

    for (a, d), (b, c) in zip(edge, edge[1:]):
        part.face([lift(a, proud), lift(b, proud), lift(c, proud), lift(d, proud)], colour, (sign, 0, 0), mat)
        for p, q, o in ((a, b, d), (d, c, a)):
            part.face([lift(p, proud), lift(q, proud), lift(q, -0.004), lift(p, -0.004)], colour,
                      (0, float(p[1] - o[1]), float(p[0] - o[0])), mat)


def flank_plate(part, poly, proud, colour, sign, wide=0.08):
    """A raised plate on a flank, from its outline in the side view."""
    ring = []
    for i, a in enumerate(poly):
        b = poly[(i + 1) % len(poly)]
        steps = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / wide))
        for k in range(steps):
            z, y = a[0] + (b[0] - a[0]) * k / steps, a[1] + (b[1] - a[1]) * k / steps
            x = side_x(z, y)
            ring.append((sign * (x + proud), y, z))
    part.slab(ring, (-sign * (proud + 0.02), 0, 0), colour)


def band(part, outer, inner, proud, colour, sign, steps):
    """The cladding of a wheel arch, between its outer and inner curves."""
    za, zb = outer[0][0], outer[-1][0]
    zc, zd = inner[0][0], inner[-1][0]
    rows = []
    for k in range(steps + 1):
        t = k / steps
        a, b = za + (zb - za) * t, zc + (zd - zc) * t
        rows.append(((a, pchip(outer, a)), (b, pchip(inner, b))))

    def lift(q, extra):
        z, y = q
        x = min(side_x(z, y) + extra, WIDTH / 2)
        return (sign * x, y, z)

    for (a, d), (b, c) in zip(rows, rows[1:]):
        part.face([lift(a, proud), lift(b, proud), lift(c, proud), lift(d, proud)], colour, (sign, 0, 0))
        part.face([lift(a, proud), lift(b, proud), lift(b, -0.01), lift(a, -0.01)], colour, (0, 1, 0))
        # The inside of the wheel house.
        part.face([lift(d, proud), lift(c, proud), (sign * 0.55, c[1], c[0]), (sign * 0.55, d[1], d[0])],
                  "black", (0, -1, 0))


def slab_on_end(part, outline, proud, back, colour, mirrored=True, rim="black", mat="paint", step=0.09):
    """A part on the nose or tail from its outline (x, y) as seen from that end.

    It is laid as a grid so that it follows the rounded surface instead of cutting through it.
    """
    way = 1 if back else -1
    for flip in ((1, -1) if mirrored else (1,)):
        # The low parts are squeezed up, clear of the approach and departure lines.
        floor, lowest = (0.45, 0.26) if back else (0.27, 0.27)
        pts = [(max(-0.72, min(0.72, x)) * flip,
                y if y >= 0.62 else floor + max(0.0, y - lowest) * (0.62 - floor) / (0.62 - lowest))
               for x, y in outline]
        if len(pts) == 4:
            a, b, c, e = (np.array(p) for p in pts)
            nu = max(1, int(math.ceil(max(np.linalg.norm(b - a), np.linalg.norm(c - e)) / step)))
            nv = max(1, int(math.ceil(max(np.linalg.norm(e - a), np.linalg.norm(c - b)) / (step * [0.6, 1.2, 1.6][0 if len(SKIN) == 1 else 2]))))
        else:
            continue

        def at(u, v, out=proud):
            q = (a + (b - a) * u) * (1 - v) + (e + (c - e) * u) * v
            x, y = float(q[0]), float(q[1])
            return (x, y, end_z(x, y, back) + way * out)

        for i in range(nu):
            for j in range(nv):
                part.face([at(i / nu, j / nv), at((i + 1) / nu, j / nv), at((i + 1) / nu, (j + 1) / nv),
                           at(i / nu, (j + 1) / nv)], colour, (0, 0, way), mat)
        rimline = ([(i / nu, 0) for i in range(nu)] + [(1, j / nv) for j in range(nv)]
                   + [(1 - i / nu, 1) for i in range(nu)] + [(0, 1 - j / nv) for j in range(nv)])
        mid = at(0.5, 0.5)
        for k, p in enumerate(rimline):
            q = rimline[(k + 1) % len(rimline)]
            m, n = at(*p), at(*q)
            part.face([m, n, at(*q, -0.035), at(*p, -0.035)], rim,
                      ((m[0] + n[0]) / 2 - mid[0], (m[1] + n[1]) / 2 - mid[1], 0.0), mat)


def FP(px, py):
    """A point of the official front view (918 x 737 crop): (x, y)."""
    return (459 - px) / 465.0, (733 - py) / 445.0


def RP(px, py):
    """A point of the official rear view (897 x 753 crop): (x, y)."""
    return (px - 450) / 467.0, (752 - py) / 455.0


def rect(f, x0, y0, x1, y1):
    return [f(x0, y0), f(x1, y0), f(x1, y1), f(x0, y1)]


def front_end(parts, d):
    grade, bumper = parts["grade"], parts["para_choque_dianteiro"]
    lamps = {"e": Part(), "d": Part()}
    wide = [0.11, 0.18, 0.9][d.level]

    def slab(part, outline, proud, colour, mirrored=True, rim="black"):
        slab_on_end(part, outline, proud, False, colour, mirrored=mirrored, rim=rim, step=wide)

    # Grille: black panel and three rows of slats in four columns.
    slab(grade, rect(FP, 232, 308, 459, 455), 0.012, "black")
    if d.level == 0:
        for row in range(3):
            y = 332 + row * 40
            for a, b in ((240, 292), (304, 366), (378, 456)):
                slab(grade, rect(FP, a, y, b, y + 13), 0.022, "gun")
    elif d.level == 1:
        for row in range(3):
            slab(grade, rect(FP, 242, 332 + row * 40, 456, 345 + row * 40), 0.016, "gun")
    # The light line across the top of the grille.
    slab(grade, rect(FP, 232, 297, 459, 308), 0.014, "lamp")
    for flip, key in ((1, "d"), (-1, "e")):
        lamp = lamps[key]

        def one(outline, proud, colour, rim="black"):
            slab(lamp, [(x * flip, y) for x, y in outline], proud, colour, mirrored=False, rim=rim)

        # FP gives +x for the left of the picture, which is the car's right.
        one([FP(56, 290), FP(232, 296), FP(232, 345), FP(66, 338)], 0.022, "black")
        one([FP(60, 294), FP(229, 299), FP(229, 313), FP(62, 309)], 0.034, "lamp")
        if d.level == 0:
            for x in (122, 150, 178):
                one([FP(x, 322), FP(x + 20, 322), FP(x + 20, 337), FP(x, 337)], 0.034, "chrome")
        one([FP(56, 370), FP(142, 374), FP(142, 496), FP(60, 490)], 0.022, "black")
        if d.level == 0:
            for y in (390, 440):
                one(rect(FP, 70, y, 128, y + 36), 0.032, "lens", "silver")
    # Skid plate, lower intake and sensor box.
    slab(bumper, rect(FP, 232, 478, 459, 502), 0.014, "silver", rim="gun")
    slab(bumper, [FP(122, 604), FP(152, 478), FP(232, 478), FP(236, 583)], 0.014, "silver", rim="gun")
    slab(bumper, [FP(122, 604), FP(236, 583), FP(459, 583), FP(459, 606)], 0.016, "silver", rim="gun")
    slab(bumper, rect(FP, 238, 502, 459, 583), 0.004, "black")
    if d.level == 0:
        for y in (528, 555):
            slab(bumper, rect(FP, 246, y, 452, y + 6), 0.012, "gun")
        slab(bumper, rect(FP, 432, 525, 459, 580), 0.018, "dark")
    for key in lamps:
        parts["farol_" + key] = lamps[key]


def rear_end(parts, d):
    gate, bumper = parts["porta_malas"], parts["para_choque_traseiro"]
    wide = [0.11, 0.18, 0.9][d.level]

    def end_slab(part, outline, proud, back, colour, mirrored=True, rim="black"):
        slab_on_end(part, outline, proud, back, colour, mirrored, rim, step=wide)
    # The full width light bar of the 2025 car.
    end_slab(gate, rect(RP, 150, 260, 450, 309), 0.006, True, "black")
    end_slab(gate, rect(RP, 156, 262, 450, 273), 0.012, True, "tail")
    lamps = {"e": Part(), "d": Part()}
    for flip, key in ((1, "e"), (-1, "d")):
        def one(outline, proud, colour, rim="black"):
            end_slab(lamps[key], [(x * flip, y) for x, y in outline], proud, True, colour, mirrored=False, rim=rim)

        one([RP(66, 260), RP(150, 260), RP(150, 310), RP(76, 308)], 0.012, "black")
        one([RP(84, 264), RP(146, 264), RP(146, 278), RP(112, 278), RP(112, 303), RP(84, 303)], 0.02, "tail")
        one([RP(120, 282), RP(146, 282), RP(146, 301), RP(120, 301)], 0.016, "gun")
        one([RP(60, 456), RP(94, 458), RP(90, 515), RP(62, 505)], 0.008, "tail")
    end_slab(bumper, [RP(118, 540), RP(160, 468), RP(230, 468), RP(230, 520)], 0.012, True, "silver", rim="gun")
    end_slab(bumper, [RP(118, 540), RP(230, 520), RP(230, 600), RP(112, 625)], 0.012, True, "silver", rim="gun")
    end_slab(bumper, rect(RP, 230, 468, 450, 482), 0.012, True, "silver", rim="gun")
    end_slab(bumper, [RP(112, 625), RP(230, 600), RP(450, 600), RP(450, 632)], 0.014, True, "silver",
             rim="gun")
    end_slab(bumper, rect(RP, 232, 484, 450, 520), 0.006, True, "black")
    if d.level == 0:
        for x in range(240, 420, 58):
            end_slab(bumper, rect(RP, x, 495, x + 40, 508), 0.012, True, "gun")
    for key in lamps:
        parts["lanterna_" + key] = lamps[key]


def flanks(parts, d):
    body = parts["carroceria"]
    for sign in (1, -1):
        for outer, inner in zip(ARCH_OUT, ARCH_IN):
            band(body, outer, inner, 0.024, "black", sign, [15, 8, 3][d.level])
        wide = [0.09, 0.2, 0.6][d.level]
        if d.level == 2:
            flank_plate(body, line((600, 566), (1392, 566), (1400, 606), (594, 606)), 0.010, "black", sign, wide)
            continue
        # Sill cladding.
        flank_plate(body, line((600, 566), (1392, 566), (1400, 606), (594, 606)), 0.010, "black", sign, wide)
        flank_plate(body, [S(1756, 255), S(1868, 254), S(1872, 302), S(1800, 298)], 0.008, "black", sign, wide)
        flank_plate(body, [S(1790, 262), S(1870, 262), S(1868, 280), S(1812, 278)], 0.012, "tail", sign, wide)
        flank_plate(body, [S(1842, 470), S(1896, 458), S(1868, 552), S(1796, 592), S(1786, 574), S(1836, 540)],
                    0.008, "silver", sign, wide)
        ribbon(body, line((620, 582), (1000, 586), (1380, 582)), 0.014, 0.014, "silver", sign)
    if d.level == 2:
        return
    for name, (a, b, y) in {"dianteira": (940, 1056, 294), "traseira": (1398, 1514, 280)}.items():
        for sign, key in ((-1, "e"), (1, "d")):
            h = Part()
            flank_plate(h, [S(a - 6, y - 17), S(b + 6, y - 21), S(b + 6, y + 13), S(a - 6, y + 17)], 0.004,
                        "black", sign)
            ribbon(h, [S(a, y - 3), S((a + b) / 2, y - 7), S(b, y - 9)], 0.026, 0.030, "chrome", sign)
            parts["macaneta_%s_%s" % (name, key)] = h


def mirrors(parts, d):
    for sign, key in ((-1, "e"), (1, "d")):
        m = Part()
        n = [14, 10, 6][d.level]
        zc, yc = S(708, 215)
        rings = []
        for x, ry, rz, lift, back in [(0.855, 0.045, 0.050, -0.012, 0.0), (0.905, 0.080, 0.085, 0.0, 0.0),
                                      (0.990, 0.078, 0.080, 0.008, 0.016), (1.025, 0.040, 0.045, 0.012, 0.028)]:
            ring = []
            for i in range(n):
                a = math.tau * i / n
                c, s = math.cos(a), math.sin(a)
                ring.append((sign * x, yc + lift + ry * math.copysign(abs(s) ** 0.7, s),
                             zc + back + rz * math.copysign(abs(c) ** 0.7, c)))
            rings.append(ring)
        mid = Vector((sign * 0.94, yc, zc))
        for k in range(3):
            for i in range(n):
                j = (i + 1) % n
                quad = [rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]]
                away = sum((Vector(p) for p in quad), Vector()) / 4 - mid
                low = math.sin(math.tau * (i + 0.5) / n) < -0.35
                m.face(quad, "black" if low else "white", away)
        m.face(rings[-1], "white", (sign, 0, 0))
        m.face([(sign * 0.875, yc - 0.045, zc + 0.087), (sign * 0.995, yc - 0.035, zc + 0.098),
                (sign * 0.995, yc + 0.055, zc + 0.098), (sign * 0.875, yc + 0.055, zc + 0.087)], "lens", (0, 0, 1))
        m.box((sign * 0.83, yc - 0.055, zc), (0.09, 0.035, 0.07), "black", 0.008)
        parts["retrovisor_" + key] = m


def top_parts(parts, d):
    body = parts["carroceria"]
    # Spoiler over the backlight.
    prof = [S(1555, 50), S(1700, 66), S(1768, 84), S(1762, 94), S(1735, 102), S(1690, 90), S(1570, 66)]
    mz, my = sum(p[0] for p in prof) / len(prof), sum(p[1] for p in prof) / len(prof)
    half = 0.56
    for i in range(len(prof)):
        a, b = prof[i], prof[(i + 1) % len(prof)]
        body.face([(-half, a[1], a[0]), (half, a[1], a[0]), (half, b[1], b[0]), (-half, b[1], b[0])], "dark",
                  (0, (a[1] + b[1]) / 2 - my, (a[0] + b[0]) / 2 - mz))
        for sign in (1, -1):
            body.face([(sign * half, my, mz), (sign * half, a[1], a[0]), (sign * half, b[1], b[0])], "dark",
                      (sign, 0, 0))
    z = S(1752, 0)[0]
    body.box((0.0, 1.475, z - 0.03), (0.34, 0.022, 0.03), "tail")
    # Roof rails: the top of the car with rails, 1.635 m.
    rail = [(S(880, 0)[0], 1.565), (S(960, 0)[0], 1.615), (0.0, HEIGHT_RAILS), (0.55, 1.628), (S(1450, 0)[0], 1.590)]
    rail = rail if d.level < 2 else [rail[0], rail[2], rail[-1]]
    for sign in (1, -1):
        for (za, ya), (zb, yb) in zip(rail, rail[1:]):
            x = sign * 0.535
            body.face([(x - 0.022, ya, za), (x + 0.022, ya, za), (x + 0.022, yb, zb), (x - 0.022, yb, zb)], "black",
                      (0, 1, 0))
            for off in (-0.022, 0.022):
                body.face([(x + off, ya, za), (x + off, ya - 0.05, za), (x + off, yb - 0.05, zb),
                           (x + off, yb, zb)], "black", (off, 0, 0))
    if d.level == 2:
        g = Part()
        base = top_y(0.12)
        for sign, mat in ((-1, "siren_red"), (1, "siren_blue")):
            g.box((sign * 0.25, base + 0.075, 0.12), (0.46, 0.09, 0.25), "black", 0.0, mat)
        parts["giroflex"] = g
        body.box((0.22, (CLEARANCE + 0.30) / 2, 0.45), (0.9, 0.30 - CLEARANCE, 0.06), "black")
        return
    # Antenna.
    a = Part()
    fin = [S(1462, 36), S(1540, 22), S(1588, 6), S(1594, 14), S(1592, 50)]
    for sign in (1, -1):
        ring = [(sign * (0.028 if y < 1.66 else 0.008), y, z) for z, y in fin]
        for i in range(1, len(ring) - 1):
            a.face([ring[0], ring[i], ring[i + 1]], "black", (sign, 0.2, 0))
    for i in range(len(fin)):
        (z, y), (u, v) = fin[i], fin[(i + 1) % len(fin)]
        t, q = (0.028 if y < 1.66 else 0.008), (0.028 if v < 1.66 else 0.008)
        a.face([(-t, y, z), (t, y, z), (q, v, u), (-q, v, u)], "black", (0, 1, 0))
    parts["antena"] = a
    # Light bar: red on the left, blue on the right.
    g = Part()
    z = 0.12
    base = top_y(z)
    for sign in (1, -1):
        g.box((sign * 0.34, base + 0.014, z), (0.11, 0.05, 0.17), "black", 0.01)
    g.box((0.0, base + 0.046, z), (0.98, 0.024, 0.27), "black")
    g.box((0.0, base + 0.092, z), (0.10, 0.066, 0.23), "chrome", 0.016)
    for sign, mat in ((-1, "siren_red"), (1, "siren_blue")):
        for i in range(2):
            g.box((sign * (0.14 + i * 0.205), base + 0.094, z), (0.19, 0.07, 0.25), "black", 0.025, mat)
    parts["giroflex"] = g
    # Wipers.
    for name, pairs in (("limpador_dianteiro", [((0.06, 0), (0.52, 0)), ((-0.52, 0), (-0.08, 0))]),):
        w = Part()
        z = COWL + 0.06
        for (x0, _), (x1, _) in pairs:
            w.box(((x0 + x1) / 2, top_y(z) + 0.004, z), (abs(x1 - x0), 0.014, 0.022), "black")
        parts[name] = w
    w = Part()
    x, y = RP(530, 188)
    y += 0.02
    zz = float(np.interp(y, [TOP[-6][1], TOP[-5][1]][::-1], [TOP[-6][0], TOP[-5][0]][::-1])) + 0.02
    w.box((x, y, zz), (0.36, 0.024, 0.03), "black")
    w.box((0.0, y - 0.012, zz - 0.01), (0.06, 0.04, 0.045), "black")
    parts["limpador_traseiro"] = w
    # Underbody: the lowest thing between the axles, at the official clearance.
    # The belly, and the lowest thing under it (the exhaust box) at the official clearance.
    body.box((0.0, 0.30, 0.0), (1.05, 0.06, 1.75), "black")
    body.box((0.22, (CLEARANCE + 0.28) / 2, 0.45), (0.22, 0.28 - CLEARANCE, 0.05), "black")


def interior(parts, d):
    s = Part()
    for x in (-0.36, 0.36):
        s.box((x, 0.80, -0.10), (0.46, 0.14, 0.46), "seat", 0.04)
        s.box((x, 1.08, 0.14), (0.44, 0.50, 0.12), "seat", 0.05)
        s.box((x, 1.40, 0.17), (0.22, 0.15, 0.09), "seat", 0.04)
    s.box((0.0, 0.80, 0.78), (1.30, 0.14, 0.46), "seat", 0.04)
    s.box((0.0, 1.07, 1.03), (1.30, 0.46, 0.12), "seat", 0.05)
    s.box((0.0, 0.98, -0.78), (1.38, 0.20, 0.30), "black", 0.05)
    s.box((0.0, 0.66, 0.25), (1.50, 0.06, 2.10), "black")
    ring = [(-0.36 + 0.17 * math.cos(a), 1.08 + 0.17 * math.sin(a), -0.58 + 0.06 * math.sin(a))
            for a in np.linspace(0, math.tau, 13)]
    for a, b in zip(ring, ring[1:]):
        s.face([a, b, (b[0], b[1], b[2] + 0.035), (a[0], a[1], a[2] + 0.035)], "black")
        s.face([b, a, (a[0], a[1], a[2] + 0.035), (b[0], b[1], b[2] + 0.035)], "black")
    parts["interior"] = s


def wheel_meshes(d):
    """Tyre, rim and brake disc of a left wheel around its own centre (hub towards -X)."""
    n = d.round

    def turn(x, r, a):
        return (x, r * math.sin(a), r * math.cos(a))

    def revolve(part, profile, colours, out):
        for k in range(len(profile) - 1):
            (xa, ra), (xb, rb) = profile[k], profile[k + 1]
            for i in range(n):
                a, b = math.tau * i / n, math.tau * (i + 1) / n
                quad = [turn(xa, ra, a), turn(xa, ra, b), turn(xb, rb, b), turn(xb, rb, a)]
                part.face(quad, colours[k], out((a + b) / 2, k))

    h = TYRE_W / 2
    tyre, rim, disc = Part(), Part(), Part()
    if d.level == 0:
        profile = [(-0.082, RIM_R + 0.012), (-h + 0.006, 0.262), (-h, 0.305), (-h + 0.014, 0.334),
                   (-h + 0.034, TYRE_R), (-0.036, TYRE_R), (-0.030, 0.336), (-0.022, TYRE_R), (0.022, TYRE_R),
                   (0.030, 0.336), (0.036, TYRE_R), (h - 0.034, TYRE_R), (h - 0.008, 0.325), (h, 0.285),
                   (0.082, RIM_R + 0.012)]
    else:
        profile = [(-0.082, RIM_R), (-h, 0.29), (-h + 0.035, TYRE_R), (h - 0.035, TYRE_R), (h, 0.29),
                   (0.082, RIM_R)]
    mid = (len(profile) - 1) / 2
    revolve(tyre, profile, ["tyre"] * (len(profile) - 1),
            lambda a, k: (-1.0 if k < mid - 2 else (1.0 if k > mid + 1 else 0.0), math.sin(a), math.cos(a)))
    half = RIM_W / 2
    revolve(rim, [(-half, RIM_R + 0.012), (-half - 0.012, RIM_R - 0.004), (-half - 0.002, RIM_R - 0.020)],
            ["silver", "silver"], lambda a, k: (-1, 0, 0))
    revolve(rim, [(-half - 0.002, RIM_R - 0.020), (0.03, RIM_R - 0.026)], ["dark"],
            lambda a, k: (0, -math.sin(a), -math.cos(a)))
    revolve(rim, [(0.075, RIM_R + 0.012), (0.075, 0.0)], ["black"], lambda a, k: (1, 0, 0))
    if d.level < 2:
        def spoke(pts, x, deep, colour, side):
            ring = [turn(x, r, a) for r, a in pts]
            rim.slab(ring, (deep, 0, 0), colour, rim=side)

        for i in range(5):
            a = math.tau * i / 5 + math.pi / 2
            spoke([(0.055, a - 0.30), (0.125, a - 0.12), (0.198, a - 0.31), (0.198, a - 0.06), (0.115, a + 0.02),
                   (0.055, a + 0.12)], -half - 0.004, 0.030, "silver", "gun")
            spoke([(0.055, a + 0.12), (0.115, a + 0.02), (0.198, a - 0.06), (0.198, a + 0.20), (0.125, a + 0.21),
                   (0.055, a + 0.40)], -half + 0.008, 0.026, "gun", "black")
    else:
        revolve(rim, [(-half, RIM_R - 0.02), (-half - 0.006, 0.05)], ["silver"], lambda a, k: (-1, 0, 0))
    revolve(rim, [(-half - 0.012, 0.0), (-half - 0.012, 0.030), (-half + 0.002, 0.070)], ["black", "gun"],
            lambda a, k: (-1, 0, 0))
    if d.level == 0:
        for i in range(5):
            a = math.tau * i / 5 + math.pi / 2 + math.pi / 5
            y, z = 0.050 * math.sin(a), 0.050 * math.cos(a)
            ring = [(-half - 0.016, y + 0.009 * math.sin(math.tau * k / 6), z + 0.009 * math.cos(math.tau * k / 6))
                    for k in range(6)]
            rim.slab(ring, (0.012, 0, 0), "chrome")
    if d.level == 0:
        revolve(disc, [(-0.020, 0.160), (-0.020, 0.060)], ["gun"], lambda a, k: (-1, 0, 0))
        revolve(disc, [(-0.020, 0.160), (0.004, 0.160)], ["gun"], lambda a, k: (0, math.sin(a), math.cos(a)))
        disc.box((0.0, 0.085, 0.105), (0.05, 0.075, 0.09), "red", 0.01)
    return tyre, rim, disc


WHEELS = {"de": (-TRACK_F / 2, AXLE_F), "dd": (TRACK_F / 2, AXLE_F),
          "te": (-TRACK_R / 2, AXLE_R), "td": (TRACK_R / 2, AXLE_R)}


def under(z):
    """The lowest the body may reach: the line that leaves the tyre at the official angle."""
    out, angle = (AXLE_F - z, APPROACH) if z < 0 else (z - AXLE_R, DEPARTURE)
    a = math.radians(angle)
    if out <= TYRE_R:
        return CLEARANCE
    return max(CLEARANCE, math.tan(a) * (out - TYRE_R * math.tan(a / 2)) + 0.001)


def tangent_angle(out, y):
    """The angle of the line from the tyre to a point of an overhang."""
    lo, hi = 0.0, math.radians(80)
    for _ in range(40):
        m = (lo + hi) / 2
        if math.tan(m) * (out - TYRE_R * math.tan(m / 2)) < y:
            lo = m
        else:
            hi = m
    return math.degrees(lo)


def build(level):
    d = Detail(level)
    parts = shell(d)
    for name in ("carroceria", "capo", "porta_malas", "para_choque_dianteiro", "para_choque_traseiro", "grade",
                 "vidros"):
        parts.setdefault(name, Part())
    front_end(parts, d)
    rear_end(parts, d)
    flanks(parts, d)
    mirrors(parts, d)
    top_parts(parts, d)
    if level == 0:
        interior(parts, d)
    # Keep the body inside the official box.
    for name, p in parts.items():
        if name.startswith("retrovisor"):
            continue
        p.points = [(max(-WIDTH / 2, min(WIDTH / 2, x)), y, max(NOSE, min(TAIL, z))) for x, y, z in p.points]

    # Nothing hangs under the official clearance, approach and departure angles.
    for name, p in parts.items():
        p.points = [(x, max(y, under(z)), NOSE if z < NOSE + 0.012 else TAIL if z > TAIL - 0.012 else z)
                    for x, y, z in p.points]
    root = empty("creta_police")
    if level == 0:
        for name, p in parts.items():
            if p.faces:
                p.object(name, root)
    else:
        whole = Part()
        for p in parts.values():
            for ids, (colour, mat) in zip(p.faces, p.skins):
                whole.face([p.points[i] for i in ids], colour, None, mat)
        whole.object("corpo", root)
    tyre, rim, disc = wheel_meshes(d)
    shared = {}
    for key, (x, z) in WHEELS.items():
        hub = empty("roda_" + key, root, (x, TYRE_R, z))
        hub.rotation_euler = (0, 0, 0 if x < 0 else math.pi)
        for name, p in (("pneu", tyre), ("aro", rim), ("disco", disc)):
            if not p.faces:
                continue
            if name not in shared:
                shared[name] = p.object("%s_%s" % (name, key), hub)
            else:
                obj = bpy.data.objects.new("%s_%s" % (name, key), shared[name].data)
                bpy.context.collection.objects.link(obj)
                obj.parent = hub
    return root


def family(obj):
    yield obj
    for child in obj.children:
        yield from family(child)


def triangles(root):
    return sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in family(root) if o.type == "MESH")


# ---------------------------------------------------------------- checks
def measure(root):
    bpy.context.view_layer.update()

    def pts(skip=(), only=None):
        for o in family(root):
            if o.type != "MESH" or o.name.startswith(skip) or (only and not o.name.startswith(only)):
                continue
            for v in o.data.vertices:
                p = o.matrix_world @ v.co
                yield (p.x, p.z, -p.y)

    wheels = ("pneu", "aro", "disco")
    body = np.array(list(pts(skip=wheels + ("retrovisor", "antena", "giroflex", "limpador"))))
    no_rails = [y for x, y, z in pts(skip=wheels + ("retrovisor", "antena", "giroflex", "limpador"))
                if not (abs(abs(x) - 0.535) < 0.04 and y > 1.5)]
    low = np.array([p for p in body])
    front = low[low[:, 2] < AXLE_F - 0.05]
    rear = low[low[:, 2] > AXLE_R + 0.05]
    hubs = {k: root.children and None for k in WHEELS}
    for o in root.children:
        if o.name.startswith("roda_"):
            p = o.matrix_world.translation
            hubs[o.name[5:7]] = (p.x, p.z, -p.y)
    tyre = np.array([(v.co.x, v.co.z, -v.co.y) for v in
                     next(o for o in family(root) if o.name.startswith("pneu")).data.vertices])
    return {
        "comprimento": float(body[:, 2].max() - body[:, 2].min()),
        "largura_sem_retrovisores": float(body[:, 0].max() - body[:, 0].min()),
        "altura_sem_barras": float(max(no_rails)),
        "altura_com_barras": float(body[:, 1].max()),
        "entre_eixos": float(hubs["te"][2] - hubs["de"][2]),
        "bitola_dianteira": float(hubs["dd"][0] - hubs["de"][0]),
        "bitola_traseira": float(hubs["td"][0] - hubs["te"][0]),
        "altura_livre": float(body[:, 1].min()),
        "diametro_pneu": float(2 * np.hypot(tyre[:, 1], tyre[:, 2]).max()),
        "largura_pneu": float(tyre[:, 0].max() - tyre[:, 0].min()),
        "angulo_entrada": float(min(tangent_angle(AXLE_F - z, y) for x, y, z in front if AXLE_F - z > TYRE_R)),
        "angulo_saida": float(min(tangent_angle(z - AXLE_R, y) for x, y, z in rear if z - AXLE_R > TYRE_R)),
        "balanco_dianteiro": float(AXLE_F - body[:, 2].min()),
        "balanco_traseiro": float(body[:, 2].max() - AXLE_R),
        "largura_com_retrovisores": float(2 * max(abs(x) for x, y, z in pts(only="retrovisor"))),
    }


def export(root, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in family(root):
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_format="GLB",
                              export_yup=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(WORK, exist_ok=True)
    report = {"triangulos": {}}
    bpy.ops.wm.read_factory_settings(use_empty=True)
    paint_atlas()
    for level in (2, 1, 0):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        MATS.clear()
        materials()
        root = build(level)
        report["triangulos"]["LOD%d" % level] = triangles(root)
        print("PARTS", level, {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons)
                               for o in family(root) if o.type == "MESH"})
        if level == 0:
            report["medidas"] = measure(root)
            export(root, "creta_police")
            report["componentes"] = sorted(o.name for o in family(root))
            bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "tools/creta/creta_police.blend"))
        else:
            export(root, "creta_police_lod%d" % level)
    with open(os.path.join(WORK, "medidas.json"), "w") as f:
        json.dump(report, f, indent=1, ensure_ascii=False)
    print("RESULT", json.dumps({k: v for k, v in report.items() if k != "componentes"}))


main()
