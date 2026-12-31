# Carrinhos de açaí e de cachorro-quente, um objeto por elemento, para voarem soltos.
# Uso: /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
#        --python art/carrinhos/src/carrinhos.py
# Grava art/carrinhos/acai.glb e art/carrinhos/cachorro.glb. Com "-- prancha saida.png"
# também renderiza os dois lado a lado.
# Eixos: X comprimento (cabo em -X), Z altura, -Y a frente com o letreiro.
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def hexa(text):
    return tuple(int(text[i:i + 2], 16) / 255 for i in (0, 2, 4))


PURPLE = hexa("7b1f8e")
MAGENTA = hexa("b026c4")
TEAL = hexa("2fbfb4")
TEAL_D = hexa("22948f")
ACAI = hexa("561050")
CREAM = hexa("fff2d8")
LIME = hexa("8fd62a")
METAL = hexa("8793ad")
METAL_D = hexa("5f6b88")
TIRE = hexa("3d3b46")
GRIP = hexa("2b2a33")
RED = hexa("d92f26")
YELLOW = hexa("ffc21a")
BUN = hexa("e8892c")
BUN_D = hexa("c96a1e")
SAUSAGE = hexa("c22f1f")
BLUE = hexa("3f8fdc")
GLASS = hexa("86c8f2")
HUB = hexa("4a6590")
WEAR = hexa("9a93a4")

rng = random.Random(7)


def tone(color, k):
    if k >= 1:
        return tuple(c + (1 - c) * (k - 1) for c in color)
    return tuple(c * k for c in color)


def finish(obj, bevel=0.0, segments=1):
    """Chanfra, achata o sombreado e pinta: topo claro, baixo escuro, quina acesa."""
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    base = {f: f.material_index for f in bm.faces}
    colors = obj["colors"]
    edge_faces = set()
    if bevel > 0:
        sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(35)]
        made = bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=segments, affect="EDGES",
                               profile=0.6, clamp_overlap=True)
        edge_faces = set(made["faces"])
    bm.normal_update()
    zs = [v.co.z for v in bm.verts]
    low, high = min(zs), max(zs)
    layer = bm.loops.layers.color.new("Col")
    for f in bm.faces:
        color = colors[f.material_index if f.material_index < len(colors) else 0]
        light = 1.0 + 0.10 * f.normal.z if f.normal.z > 0 else 1.0 + 0.24 * f.normal.z
        if f in edge_faces:
            light *= 1.17
        light *= rng.uniform(0.975, 1.025)
        for loop in f.loops:
            h = (loop.vert.co.z - low) / max(high - low, 0.001)
            c = tone(color, light * (0.88 + 0.2 * h))
            loop[layer] = (*[max(0, min(1, x)) for x in c], 1.0)
        f.smooth = False
    bm.to_mesh(me)
    bm.free()
    return obj


def make(name, verts, faces, color, mats=None, colors=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    obj["colors"] = [list(c) for c in (colors or [color])]
    for i in range(len(colors or [color])):
        me.materials.append(None)
    if mats:
        for poly, m in zip(me.polygons, mats):
            poly.material_index = m
    return obj


def hexahedron(name, low, high, color):
    """low e high: quatro cantos cada, no mesmo sentido."""
    faces = [(3, 2, 1, 0), (4, 5, 6, 7)]
    for i in range(4):
        j = (i + 1) % 4
        faces.append((i, j, j + 4, i + 4))
    return make(name, list(low) + list(high), faces, color)


def box(name, center, size, color, taper=1.0):
    cx, cy, cz = center
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    low = [(cx + x * hx * taper, cy + y * hy * taper, cz - hz) for x, y in corners]
    high = [(cx + x * hx, cy + y * hy, cz + hz) for x, y in corners]
    return hexahedron(name, low, high, color)


def rings(name, loops, color, colors=None, pick=None, cap=True):
    """Casca fechada ligando anéis de mesmo número de pontos."""
    n = len(loops[0])
    verts = [v for loop in loops for v in loop]
    faces, mats = [], []
    for r in range(len(loops) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
            mats.append(pick(r, i) if pick else 0)
    if cap:
        faces.append(tuple(reversed(range(n))))
        mats.append(pick(0, 0) if pick else 0)
        faces.append(tuple(range((len(loops) - 1) * n, len(loops) * n)))
        mats.append(pick(len(loops) - 2, 0) if pick else 0)
    return make(name, verts, faces, color, mats, colors)


def circle(center, radius, n, axis="Z", turn=0.0):
    out = []
    for i in range(n):
        a = turn + i * math.tau / n
        c, s = math.cos(a) * radius, math.sin(a) * radius
        x, y, z = center
        out.append({"Z": (x + c, y + s, z), "Y": (x + s, y, z + c), "X": (x, y + c, z + s)}[axis])
    return out


def tube(name, path, radius, color, n=8, colors=None, pick=None):
    """Tubo ao longo de um caminho; radius pode ser uma lista."""
    pts = [Vector(p) for p in path]
    radii = radius if isinstance(radius, (list, tuple)) else [radius] * len(pts)
    loops = []
    side = None
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if side is None:
            side = d.orthogonal().normalized()
        side = (side - d * side.dot(d)).normalized()
        up = d.cross(side)
        loops.append([p + (side * math.cos(a) + up * math.sin(a)) * radii[i]
                      for a in [k * math.tau / n for k in range(n)]])
    return rings(name, loops, color, colors, pick)


def join(target, others):
    """Junta enfeites (já pintados) ao elemento."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in others:
        o.select_set(True)
    target.select_set(True)
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.join()
    return target


def decal(name, outline, y, color, depth=0.012, lean=None):
    """Polígono no plano XZ, saltado da face em y para -Y (ou +Y se depth < 0).
    lean(z) acompanha a parede inclinada."""
    lean = lean or (lambda z: 0.0)
    back = [(x, y + lean(z) + (0.004 if depth > 0 else -0.004), z) for x, z in outline]
    front = [(x, y + lean(z) - depth, z) for x, z in outline]
    n = len(outline)
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, i + n, j + n, j))
    return finish(make(name, back + front, faces, color))


def chips(name, x0, x1, z0, z1, y, count, lean=None, sign=1):
    """Lascas de tinta gasta perto das bordas de uma face."""
    out = []
    for k in range(count):
        edge = rng.choice((0, 1, 2, 3))
        cx = x0 + 0.05 if edge == 0 else x1 - 0.05 if edge == 1 else rng.uniform(x0 + 0.1, x1 - 0.1)
        cz = z0 + 0.04 if edge == 2 else z1 - 0.04 if edge == 3 else rng.uniform(z0 + 0.08, z1 - 0.08)
        r = rng.uniform(0.025, 0.06)
        pts = [(cx + math.cos(i * math.tau / 6) * r * rng.uniform(0.4, 1.5),
                cz + math.sin(i * math.tau / 6) * r * 0.6 * rng.uniform(0.4, 1.4)) for i in range(6)]
        pts = [(max(x0 + 0.005, min(x1 - 0.005, x)), max(z0 + 0.005, min(z1 - 0.005, z))) for x, z in pts]
        out.append(decal("%s%d" % (name, k), pts, y, WEAR, 0.004 * sign, lean))
    return out


# ---------------------------------------------------------------- peças comuns

def wheel(name, x, y, radius, width, hub, sides):
    out = -1 if y < 0 else 1
    loops = []
    for dy, r in ((-0.5, 0.86), (-0.32, 1.0), (0.32, 1.0), (0.5, 0.86)):
        loops.append(circle((x, y + dy * width, radius), radius * r, sides, "Y"))
    tire = finish(rings(name, loops, TIRE), 0.008)
    disc = finish(rings(name + "_aro", [circle((x, y + out * width * 0.5, radius), radius * 0.56, sides, "Y"),
                                        circle((x, y + out * (width * 0.5 + 0.03), radius), radius * 0.52, sides, "Y")], hub), 0.008)
    cap = finish(rings(name + "_miolo", [circle((x, y + out * (width * 0.5 + 0.03), radius), radius * 0.2, 8, "Y"),
                                         circle((x, y + out * (width * 0.5 + 0.075), radius), radius * 0.15, 8, "Y")], METAL), 0.008)
    return join(tire, [disc, cap])


def caster(name, x, y, hub):
    tire = wheel(name, x, y, 0.13, 0.09, hub, 10)
    fork = finish(box(name + "_garfo", (x - 0.02, y, 0.29), (0.09, 0.13, 0.1), METAL), 0.015)
    arm = finish(tube(name + "_haste", [(x - 0.02, y, 0.3), (x, y * 1.12, 0.13)], 0.028, METAL_D, 6))
    return join(tire, [fork, arm])


def handle(name, y):
    path = [(-0.66, y, 0.62), (-0.82, y, 0.66), (-0.9, y, 0.9), (-0.98, y, 1.02), (-1.14, y, 1.04)]
    bar = finish(tube(name, path, 0.038, METAL, 8))
    grip = finish(tube(name + "_punho", [(-0.99, y, 1.025), (-1.04, y, 1.035), (-1.22, y, 1.045), (-1.27, y, 1.045)],
                       [0.045, 0.062, 0.062, 0.045], GRIP, 8), 0.006)
    return join(bar, [grip])


def cart_body(name, color, x0, x1, top, floor):
    """Caixa afunilada; devolve o objeto, a face da frente e a inclinação dela."""
    low = [(x0 + 0.1, -0.36, floor), (x1 - 0.1, -0.36, floor), (x1 - 0.1, 0.36, floor), (x0 + 0.1, 0.36, floor)]
    high = [(x0, -0.44, top), (x1, -0.44, top), (x1, 0.44, top), (x0, 0.44, top)]
    body = finish(hexahedron(name, low, high, color), 0.03)
    lean = lambda z: -0.08 * (z - floor) / (top - floor)
    return body, -0.36, lean


def base_rail(name, x0, x1, z):
    rail = finish(box(name, ((x0 + x1) / 2, 0, z), (x1 - x0, 0.8, 0.075), METAL), 0.022)
    bolts = [finish(rings("parafuso", [circle((x, -0.4, z), 0.022, 6, "Y"), circle((x, -0.415, z), 0.018, 6, "Y")], METAL_D))
             for x in (x0 + 0.08, x1 - 0.08)]
    return join(rail, bolts)


# ---------------------------------------------------------------------- açaí

def letter_a(x, z, w, h):
    t = w * 0.3
    left = [(x, z), (x + t, z), (x + w / 2 + t * 0.15, z + h), (x + w / 2 - t * 0.55, z + h)]
    right = [(x + w - t, z), (x + w, z), (x + w / 2 + t * 0.55, z + h), (x + w / 2 - t * 0.15, z + h)]
    bar = [(x + w * 0.27, z + h * 0.25), (x + w * 0.73, z + h * 0.25), (x + w * 0.66, z + h * 0.43), (x + w * 0.34, z + h * 0.43)]
    return [left, right, bar]


def letter_c(x, z, w, h):
    outer, inner = [], []
    for i in range(11):
        a = math.radians(45 + i * 27)
        outer.append((x + w / 2 + math.cos(a) * w / 2, z + h / 2 + math.sin(a) * h / 2))
        inner.append((x + w / 2 + math.cos(a) * w * 0.2, z + h / 2 + math.sin(a) * h * 0.24))
    pieces = [[outer[i], outer[i + 1], inner[i + 1], inner[i]] for i in range(10)]
    cedilla = [(x + w * 0.44, z + 0.01), (x + w * 0.62, z + 0.01), (x + w * 0.66, z - h * 0.13),
               (x + w * 0.42, z - h * 0.27), (x + w * 0.34, z - h * 0.18), (x + w * 0.5, z - h * 0.11)]
    return pieces + [cedilla]


def lettering(y, lean, mirror):
    """AÇAÍ, levemente inclinado para a direita como pintado à mão."""
    w, h, z = 0.23, 0.26, 0.60
    shapes = []
    shapes += letter_a(-0.42, z, w, h)
    shapes += letter_c(-0.16, z + 0.008, w * 0.92, h)
    shapes += letter_a(0.08, z + 0.016, w, h)
    ix, iz = 0.35, z + 0.024
    shapes.append([(ix, iz), (ix + 0.08, iz), (ix + 0.08, iz + h), (ix, iz + h)])
    shapes.append([(ix + 0.02, iz + h + 0.035), (ix + 0.08, iz + h + 0.035), (ix + 0.17, iz + h + 0.075), (ix + 0.09, iz + h + 0.075)])
    out = []
    for i, shape in enumerate(shapes):
        pts = [(x + (zz - z) * 0.16, zz) for x, zz in shape]
        if mirror:
            out.append(decal("letra%d" % i, [(-x, zz) for x, zz in reversed(pts)], -y, CREAM, -0.014, lambda q: -lean(q)))
        else:
            out.append(decal("letra%d" % i, pts, y, CREAM, 0.014, lean))
    return out


def acai():
    parts = []
    body, y, lean = cart_body("corpo", PURPLE, -0.66, 0.74, 0.98, 0.34)
    trim = []
    for mirror in (False, True):
        face, ln, depth = (y, lean, 0.008) if not mirror else (-y, lambda q: -lean(q), -0.008)
        trim.append(decal("faixa", [(0.02, 0.36), (0.26, 0.36), (0.66, 0.72), (0.69, 0.87)], face, MAGENTA, depth, ln))
        trim.append(decal("faixa2", [(0.38, 0.36), (0.5, 0.36), (0.645, 0.49), (0.67, 0.62)], face, MAGENTA, depth, ln))
        trim += lettering(y, lean, mirror)
        trim += chips("lasca", -0.56, 0.62, 0.38, 0.96, face, 9, ln, -1 if mirror else 1)
    parts.append(join(body, trim))
    parts.append(base_rail("estrado", -0.6, 0.76, 0.32))
    counter = finish(box("tampo", (0.04, 0, 1.02), (1.5, 0.96, 0.08), METAL), 0.025)
    ledge = finish(box("aba", (0.42, 0, 1.07), (0.76, 0.98, 0.05), METAL), 0.018)
    parts.append(join(counter, [ledge]))
    for side, s in (("frente", -1), ("tras", 1)):
        parts.append(handle("cabo_" + side, s * 0.3))
        parts.append(wheel("roda_" + side, -0.45, s * 0.5, 0.31, 0.15, TEAL, 12))
        parts.append(caster("rodizio_" + side, 0.58, s * 0.36, TEAL_D))

    lid = finish(box("tampa_isopor", (0.4, -0.02, 1.2), (0.68, 0.74, 0.22), TEAL, 1.06), 0.05, 2)
    grip = finish(box("alca", (0.4, -0.415, 1.19), (0.22, 0.04, 0.06), TEAL_D), 0.012)
    parts.append(join(lid, [grip]))

    cups = None
    for i in range(3):
        z = 1.06 + i * 0.1
        cup = finish(rings("copos", [circle((-0.38, -0.2, z), 0.085, 12), circle((-0.38, -0.2, z + 0.11), 0.105, 12)], CREAM), 0.008)
        band = finish(rings("cinta", [circle((-0.38, -0.2, z + 0.045), 0.096, 12), circle((-0.38, -0.2, z + 0.072), 0.101, 12)], PURPLE, cap=False))
        cup = join(cup, [band])
        cups = cup if cups is None else join(cups, [cup])
    parts.append(cups)

    pole = [(-0.1, 0.12, 1.04), (-0.08, 0.1, 1.45), (0.1, 0.04, 1.68), (0.16, 0.02, 1.98), (0.2, 0.0, 2.3)]
    parts.append(finish(tube("haste", pole, 0.052, METAL, 8), 0.0))

    tilt = Matrix.Translation((0.2, 0, 2.12)) @ Matrix.Rotation(math.radians(7), 4, "Y")
    n = 8
    turn = math.radians(22.5)
    hem = [tilt @ Vector(p) for p in circle((0, 0, -0.02), 1.0, n, "Z", turn)]
    edge = [tilt @ Vector(p) for p in circle((0, 0, 0.08), 0.98, n, "Z", turn)]
    mid = [tilt @ Vector(p) for p in circle((0, 0, 0.27), 0.62, n, "Z", turn)]
    top = [tilt @ Vector(p) for p in circle((0, 0, 0.41), 0.12, n, "Z", turn)]
    canopy = rings("guarda_sol", [hem, edge, mid, top], PURPLE, [PURPLE, TEAL], lambda r, i: i % 2)
    parts.append(finish(canopy, 0.012))

    base = tilt @ Vector((0, 0, 0.4))
    bx, by, bz = base
    cup = finish(rings("copo_gigante", [circle((bx, by, bz), 0.2, 14), circle((bx, by, bz + 0.34), 0.29, 14)], CREAM), 0.012)
    swoosh = finish(rings("cinta_copo", [circle((bx, by, bz + 0.02), 0.207, 14), circle((bx, by, bz + 0.15), 0.246, 14)], PURPLE, cap=False))
    lip = finish(tube("borda_copo", circle((bx, by, bz + 0.345), 0.29, 14) + circle((bx, by, bz + 0.345), 0.29, 14)[:2], 0.03, CREAM, 6))
    parts.append(join(cup, [swoosh, lip]))
    loops = []
    for i, (z, r) in enumerate(((0.34, 0.265), (0.41, 0.25), (0.44, 0.19), (0.49, 0.2), (0.52, 0.13), (0.57, 0.12), (0.62, 0.02))):
        loops.append(circle((bx, by, bz + z), r, 12, "Z", i * 0.35))
    parts.append(finish(rings("acai", loops, ACAI), 0.012))
    spoon = [(bx + 0.1, by - 0.02, bz + 0.4), (bx + 0.22, by - 0.04, bz + 0.62), (bx + 0.29, by - 0.05, bz + 0.74), (bx + 0.34, by - 0.06, bz + 0.83)]
    parts.append(finish(tube("colher", spoon, [0.03, 0.035, 0.065, 0.04], LIME, 8), 0.006))
    return parts


# ------------------------------------------------------------- cachorro-quente

def capsule(name, a, b, radius, color, n=12):
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    path = [a - d * radius * 0.85, a - d * radius * 0.55, a, a.lerp(b, 0.5), b, b + d * radius * 0.55, b + d * radius * 0.85]
    return tube(name, path, [radius * 0.45, radius * 0.82, radius, radius * 1.02, radius, radius * 0.82, radius * 0.45], color, n)


def hotdog():
    parts = []
    body, y, lean = cart_body("corpo", RED, -0.66, 0.86, 0.96, 0.34)
    trim = []
    bolt = [(-0.42, 0.44), (0.12, 0.69), (0.04, 0.73), (0.34, 0.87), (0.46, 0.86), (0.28, 0.74),
            (0.74, 0.86), (0.7, 0.74), (0.14, 0.58), (0.22, 0.54)]
    bolt = [(-0.46, 0.45), (0.07, 0.83), (0.17, 0.73), (0.74, 0.89), (0.73, 0.76), (0.12, 0.56), (0.02, 0.66)]
    for mirror in (False, True):
        face, ln, depth = (y, lean, 0.012) if not mirror else (-y, lambda q: -lean(q), -0.012)
        shape = bolt if not mirror else list(reversed(bolt))
        trim.append(decal("raio", shape, face, YELLOW, depth, ln))
        trim += chips("lasca", -0.56, 0.74, 0.37, 0.94, face, 11, ln, -1 if mirror else 1)
    parts.append(join(body, trim))
    parts.append(base_rail("estrado", -0.6, 0.9, 0.32))
    parts.append(finish(box("tampo", (0.1, 0, 1.0), (1.64, 0.98, 0.08), METAL), 0.025))
    for side, s in (("frente", -1), ("tras", 1)):
        parts.append(handle("cabo_" + side, s * 0.3))
        parts.append(wheel("roda_" + side, -0.3, s * 0.52, 0.4, 0.17, HUB, 12))
        parts.append(caster("rodizio_" + side, 0.72, s * 0.36, TEAL_D))
        for end, x, x2 in (("esq", -0.55, -0.62), ("dir", 0.78, 0.86)):
            parts.append(finish(tube("poste_%s_%s" % (side, end), [(x, s * 0.4, 1.03), (x2, s * 0.4, 1.86)], 0.055, METAL, 4), 0.012))

    # Telhado de duas águas.
    x0, x1 = -0.88, 1.08
    section = [(-0.62, 1.82), (0.0, 2.04), (0.62, 1.82), (0.62, 1.93), (0.0, 2.17), (-0.62, 1.93)]
    verts = [(x0, a, b) for a, b in section] + [(x1, a, b) for a, b in section]
    faces = [(0, 1, 4, 5), (1, 2, 3, 4), (6, 11, 10, 7), (7, 10, 9, 8)]
    for i in range(6):
        j = (i + 1) % 6
        faces.append((i, i + 6, j + 6, j))
    roof = finish(make("telhado", verts, faces, YELLOW), 0.028)
    wear = chips("lasca_teto", x0 + 0.05, x1 - 0.05, 1.84, 1.92, -0.622, 7)
    parts.append(join(roof, wear))

    rise = math.radians(9)
    def place(x, z, yy=0.0):
        return (x * math.cos(rise) - z * math.sin(rise) + 0.06, yy, x * math.sin(rise) + z * math.cos(rise) + 2.4)

    parts.append(finish(capsule("pao_tras", place(-0.58, -0.05, 0.19), place(0.58, -0.05, 0.19), 0.18, BUN_D), 0.0))
    parts.append(finish(capsule("salsicha", place(-0.76, 0.08), place(0.76, 0.08), 0.135, SAUSAGE), 0.0))
    parts.append(finish(capsule("pao_frente", place(-0.55, -0.13, -0.18), place(0.55, -0.13, -0.18), 0.19, BUN), 0.0))
    # Ziguezague deitado sobre a salsicha, virado para a frente.
    wave = [place(-0.6 + i * 0.15, 0.08 + 0.15 * math.cos(a), -0.15 * math.sin(a))
            for i, a in ((i, math.radians(65 if i % 2 == 0 else -5)) for i in range(9))]
    parts.append(finish(tube("mostarda", wave, 0.045, YELLOW, 8), 0.0))
    for side, x in (("esq", -0.5), ("dir", 0.55)):
        px, _, pz = place(x, -0.3)
        foot = 2.17 - 0.24 * 0.3 / 0.62
        clip = finish(box("presilha_" + side, (px, -0.31, (foot + pz) / 2), (0.13, 0.045, max(0.1, pz - foot + 0.1)), METAL), 0.012)
        shoe = finish(box("sapata", (px, -0.33, foot + 0.015), (0.2, 0.18, 0.05), METAL), 0.012)
        screws = [finish(rings("parafuso", [circle((px, -0.33, pz + 0.01), 0.032, 8, "Y"), circle((px, -0.36, pz + 0.01), 0.027, 8, "Y")], METAL_D))]
        parts.append(join(clip, [shoe] + screws))

    for name, x, color in (("ketchup", -0.3, RED), ("frasco_mostarda", -0.07, YELLOW)):
        loops = [circle((x, -0.24, z), r, 10) for z, r in
                 ((1.04, 0.085), (1.31, 0.09), (1.37, 0.05), (1.40, 0.052), (1.43, 0.03), (1.52, 0.008))]
        parts.append(finish(rings(name, loops, color), 0.008))

    case = finish(box("vitrine", (0.48, -0.08, 1.245), (0.6, 0.62, 0.41), GLASS), 0.012)
    frame = []
    for x in (0.18, 0.78):
        for yy in (-0.39, 0.23):
            frame.append(finish(box("quina", (x, yy, 1.25), (0.05, 0.05, 0.43), METAL), 0.01))
    frame.append(finish(box("tampa_vitrine", (0.48, -0.08, 1.48), (0.68, 0.7, 0.07), METAL), 0.018))
    frame.append(finish(box("pe_vitrine", (0.48, -0.08, 1.065), (0.66, 0.68, 0.05), METAL), 0.012))
    frame.append(decal("brilho", [(0.26, 1.1), (0.36, 1.1), (0.62, 1.43), (0.52, 1.43)], -0.392, hexa("d8f0ff"), 0.004))
    parts.append(join(case, frame))
    return parts


# ------------------------------------------------------------------ exportação

def export(parts, path):
    mat = bpy.data.materials.new("tinta")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    color = nodes.new("ShaderNodeVertexColor")
    color.layer_name = "Col"
    mat.node_tree.links.new(color.outputs["Color"], nodes["Principled BSDF"].inputs["Base Color"])
    nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.55
    total = 0
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.data.materials.clear()
        o.data.materials.append(mat)
        # Origem no meio do elemento: é em volta dela que ele gira quando voa.
        lo = Vector([min(v.co[i] for v in o.data.vertices) for i in range(3)])
        hi = Vector([max(v.co[i] for v in o.data.vertices) for i in range(3)])
        mid = (lo + hi) / 2
        o.data.transform(Matrix.Translation(-mid))
        o.location = mid
        o.select_set(True)
        total += sum(len(p.vertices) - 2 for p in o.data.polygons)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_vertex_color="MATERIAL", export_yup=True)
    print("%s: %d elementos, %d triângulos" % (os.path.basename(path), len(parts), total))


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)


def render(path):
    clear()
    for build, x in ((acai, -1.5), (hotdog, 1.45)):
        parts = build()
        export_mat = bpy.data.materials.new("ver")
        export_mat.use_nodes = True
        nodes = export_mat.node_tree.nodes
        col = nodes.new("ShaderNodeVertexColor")
        col.layer_name = "Col"
        export_mat.node_tree.links.new(col.outputs["Color"], nodes["Principled BSDF"].inputs["Base Color"])
        for o in parts:
            o.data.materials.clear()
            o.data.materials.append(export_mat)
            o.location.x += x
    scene = bpy.context.scene
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = 6.4
    co = bpy.data.objects.new("cam", cam)
    co.location = (-2.2, -8, 3.2)
    co.rotation_euler = (Vector((0, 0, 1.6)) - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(co)
    scene.camera = co
    sun = bpy.data.lights.new("sol", "SUN")
    sun.energy = 2.6
    so = bpy.data.objects.new("sol", sun)
    so.rotation_euler = (math.radians(42), math.radians(-28), 0)
    scene.collection.objects.link(so)
    world = bpy.data.worlds.new("mundo")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.75, 0.82, 0.95, 1)
    bg.inputs["Strength"].default_value = 0.75
    scene.world = world
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 860
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


clear()
for build, name in ((acai, "acai"), (hotdog, "cachorro")):
    export(build(), os.path.join(HERE, name + ".glb"))
    clear()
if "prancha" in sys.argv:
    render(os.path.abspath(sys.argv[sys.argv.index("prancha") + 1]))
