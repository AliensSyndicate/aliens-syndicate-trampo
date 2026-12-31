# Common parts of the vehicle models of TRAMPO. Coordinates are those of the game, in
# metres: x to the right, y up from the ground, z to the back (the nose is at -z).
#
# A model is made of nodes: "body", the wheels ("wheel_..."), each around its own hub,
# and whatever else moves. Every face carries its colour in the vertices and in UV.x the
# role the fleet shader understands (world/materials/vehicle_master.gdshader): no
# textures, one material for all of them.
import json
import math
import os
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.join(ROOT, "tools", "vehicles")
OUT = os.path.join(ROOT, "art", "vehicles")
SHOTS = os.path.join(ROOT, "build", "veiculos", "render")

# Roles, as the shader reads them. FIXED shows the colour of the vertex itself.
PAINT, GLASS, TYRE, RIM, TRIM, HEAD, TAIL, REVERSE, BLINK, ACCENT, FIXED = (
    0.0, 0.10, 0.20, 0.30, 0.40, 0.50, 0.60, 0.70, 0.80, 1.0, 1.20)

WHITE = (236, 238, 242)
BLACK = (20, 22, 27)
DARK = (44, 48, 56)
SILVER = (188, 193, 201)
CHROME = (216, 220, 226)
RED = (214, 34, 34)
AMBER = (255, 164, 24)
LAMP = (240, 244, 250)


def pchip(points, x):
    """A smooth curve through the points that never overshoots them."""
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    if x <= xs[0]:
        return ys[0]
    if x >= xs[-1]:
        return ys[-1]
    i = int(np.searchsorted(xs, x, side="right")) - 1
    h = [xs[k + 1] - xs[k] for k in range(len(xs) - 1)]
    d = [(ys[k + 1] - ys[k]) / h[k] for k in range(len(h))]

    def slope(k):
        if k == 0 or k == len(xs) - 1:
            return d[0 if k == 0 else -1]
        if d[k - 1] * d[k] <= 0:
            return 0.0
        a, b = 2 * h[k] + h[k - 1], h[k] + 2 * h[k - 1]
        return (a + b) / (a / d[k - 1] + b / d[k])

    t = (x - xs[i]) / h[i]
    m0, m1 = slope(i), slope(i + 1)
    return (ys[i] * (2 * t ** 3 - 3 * t ** 2 + 1) + h[i] * m0 * (t ** 3 - 2 * t ** 2 + t)
            + ys[i + 1] * (-2 * t ** 3 + 3 * t ** 2) + h[i] * m1 * (t ** 3 - t ** 2))


def rounded(x0, y0, x1, y1, r, n=4):
    """The outline of a rectangle with round corners."""
    r = min(r, abs(x1 - x0) / 2, abs(y1 - y0) / 2)
    out = []
    for cx, cy, a in ((x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180), (x1 - r, y0 + r, 270)):
        for i in range(n + 1):
            t = math.radians(a + 90 * i / n)
            out.append((cx + r * math.cos(t), cy + r * math.sin(t)))
    return out


def disc(cx, cy, r, n=16):
    return [(cx + r * math.cos(math.tau * i / n), cy + r * math.sin(math.tau * i / n)) for i in range(n)]


class Mesh:
    """Faces with a colour and a role each."""

    def __init__(self):
        self.verts = []
        self.faces = []
        self.paint = []

    def face(self, points, colour, role=FIXED, out=None):
        points = [Vector(p) for p in points]
        if out is not None:
            n = Vector((0, 0, 0))
            for i, a in enumerate(points):
                n += a.cross(points[(i + 1) % len(points)])
            if n.dot(Vector(out)) < 0:
                points.reverse()
        base = len(self.verts)
        self.verts.extend(points)
        self.faces.append(list(range(base, base + len(points))))
        self.paint.append((colour, role))

    def add(self, other, offset=(0, 0, 0), flip=False):
        o = Vector(offset)
        for face, (colour, role) in zip(other.faces, other.paint):
            pts = [other.verts[i] for i in face]
            if flip:
                pts = [Vector((-p.x, p.y, p.z)) for p in reversed(pts)]
            self.face([p + o for p in pts], colour, role)

    def bridge(self, a, b, colour, role=FIXED, closed=True, out=None):
        """Quads between two rows of as many points."""
        n = len(a)
        centre = sum((Vector(p) for p in list(a) + list(b)), Vector()) / (n * 2)
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            quad = [a[i], a[j], b[j], b[i]]
            keep = []
            for p in quad:
                if all((Vector(p) - Vector(q)).length > 1e-5 for q in keep):
                    keep.append(p)
            if len(keep) < 3:
                continue
            middle = sum((Vector(p) for p in keep), Vector()) / len(keep)
            self.face(keep, colour, role, out(middle) if out else middle - centre)

    def box(self, centre, size, colour, role=FIXED, bevel=0.0):
        cx, cy, cz = centre
        hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
        bevel = min(bevel, hx * 0.9, hy * 0.9, hz * 0.9)
        if bevel <= 0:
            v = [(cx + sx * hx, cy + sy * hy, cz + sz * hz) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
            for quad, n in (((0, 1, 3, 2), (-1, 0, 0)), ((4, 6, 7, 5), (1, 0, 0)), ((0, 4, 5, 1), (0, -1, 0)),
                            ((2, 3, 7, 6), (0, 1, 0)), ((0, 2, 6, 4), (0, 0, -1)), ((1, 5, 7, 3), (0, 0, 1))):
                self.face([v[i] for i in quad], colour, role, n)
            return
        rings = []
        for z, shrink in ((-hz, bevel), (-hz + bevel, 0), (hz - bevel, 0), (hz, bevel)):
            ring = rounded(-hx + shrink, -hy + shrink, hx - shrink, hy - shrink, bevel, 1)
            rings.append([(cx + x, cy + y, cz + z) for x, y in ring])
        for a, b in zip(rings, rings[1:]):
            self.bridge(a, b, colour, role, out=lambda m: m - Vector((cx, cy, m.z)))
        self.face(rings[0], colour, role, (0, 0, -1))
        self.face(rings[-1], colour, role, (0, 0, 1))

    def tube(self, path, radii, colour, role=FIXED, sides=8, caps=True):
        """A round bar along a path, with a radius at each point."""
        path = [Vector(p) for p in path]
        if not isinstance(radii, (list, tuple)):
            radii = [radii] * len(path)
        rings = []
        side = None
        for i, p in enumerate(path):
            d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            ref = side or (Vector((1, 0, 0)) if abs(d.x) < 0.9 else Vector((0, 1, 0)))
            u = (ref - d * ref.dot(d)).normalized()
            side = u
            w = d.cross(u)
            rings.append([p + (u * math.cos(math.tau * k / sides) + w * math.sin(math.tau * k / sides)) * radii[i]
                          for k in range(sides)])
        for i, (a, b) in enumerate(zip(rings, rings[1:])):
            mid = (path[i] + path[i + 1]) / 2
            self.bridge(a, b, colour, role, out=lambda m, c=mid: m - c)
        if caps:
            self.face(rings[0], colour, role, path[0] - path[1])
            self.face(rings[-1], colour, role, path[-1] - path[-2])

    def pillow(self, outline, half, colour, role=FIXED, inset=0.03, edge=0.6, x=0.0):
        """A flat shape of the side view, (z, y), given thickness with soft edges."""
        pts = [np.array(p, dtype=float) for p in outline]
        area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))
        if area < 0:
            pts.reverse()
        inner = []
        for i, p in enumerate(pts):
            a, b = pts[i - 1], pts[(i + 1) % len(pts)]
            e1, e2 = p - a, b - p
            n1 = np.array((-e1[1], e1[0])) / (np.linalg.norm(e1) or 1)
            n2 = np.array((-e2[1], e2[0])) / (np.linalg.norm(e2) or 1)
            n = n1 + n2
            n /= np.linalg.norm(n) or 1
            inner.append(p + n * inset / max(0.45, float(n.dot(n1))))
        layers = []
        for sx in (-1, 1):
            layers.append(([(x + sx * half, p[1], p[0]) for p in inner],
                           [(x + sx * half * edge, p[1], p[0]) for p in pts]))
        centre = sum((Vector((x, p[1], p[0])) for p in pts), Vector()) / len(pts)
        for sx, (near, far) in zip((-1, 1), layers):
            for tri in tessellate_polygon([[Vector((p[2], p[1], 0)) for p in near]]):
                self.face([near[i] for i in tri], colour, role, (sx, 0, 0))
            for i in range(len(pts)):
                j = (i + 1) % len(pts)
                q = [near[i], near[j], far[j], far[i]]
                self.face(q, colour, role, sum((Vector(p) for p in q), Vector()) / 4 - centre)
        a, b = layers[0][1], layers[1][1]
        for i in range(len(pts)):
            j = (i + 1) % len(pts)
            q = [a[i], a[j], b[j], b[i]]
            m = sum((Vector(p) for p in q), Vector()) / 4 - centre
            self.face(q, colour, role, (0, m.y, m.z))

    def ball(self, centre, radii, colour, role=FIXED, n=10):
        cx, cy, cz = centre
        rings = []
        for i in range(n // 2 + 1):
            lat = -math.pi / 2 + math.pi * i / (n // 2)
            rings.append([(cx + radii[0] * math.cos(lat) * math.cos(math.tau * k / n),
                           cy + radii[1] * math.sin(lat),
                           cz + radii[2] * math.cos(lat) * math.sin(math.tau * k / n)) for k in range(n)])
        for a, b in zip(rings, rings[1:]):
            self.bridge(a, b, colour, role, out=lambda m: m - Vector(centre))

    def revolve(self, profile, colour_of, n, centre=(0, 0, 0)):
        """Turns (x, radius) points around the axle, which lies along x."""
        cx, cy, cz = centre
        rings = [[(cx + x, cy + r * math.cos(math.tau * k / n), cz + r * math.sin(math.tau * k / n))
                  for k in range(n)] for x, r in profile]
        for i, (a, b) in enumerate(zip(rings, rings[1:])):
            (x0, r0), (x1, r1) = profile[i], profile[i + 1]
            # Outwards is to the left of the way along the profile.
            nx, nr = -(r1 - r0), x1 - x0
            colour, role = colour_of(i)

            def out(m, nx=nx, nr=nr):
                radial = Vector((0, m.y - cy, m.z - cz)).normalized()
                return Vector((nx, 0, 0)) + radial * nr

            self.bridge(a, b, colour, role, out=out)


class Hull:
    """A body lofted along z from curves of the side and top views."""

    def __init__(self, z0, z1, top, bottom, wide, belt, roof_wide, arches=(), tumble=0.08, soft=0.07,
                 shoulder=None, step=0.13):
        self.z0, self.z1 = z0, z1
        self.top, self.bottom, self.wide = top, bottom, wide
        self.belt, self.roof_wide = belt, roof_wide
        self.arches = arches
        self.tumble, self.soft, self.shoulder = tumble, soft, shoulder
        self.step = step

    def stations(self, level):
        step = self.step * (1, 2.2, 5)[level]
        zs = set()
        n = max(4, int(math.ceil((self.z1 - self.z0) / step)))
        for i in range(n + 1):
            zs.add(round(self.z0 + (self.z1 - self.z0) * i / n, 4))
        for extra in (self.z0 + 0.03, self.z0 + 0.09, self.z1 - 0.09, self.z1 - 0.03):
            zs.add(round(extra, 4))
        for az, _, r in self.arches:
            k = (10, 6, 3)[level]
            for i in range(k + 1):
                z = az - r * math.cos(math.pi * i / k)
                if self.z0 < z < self.z1:
                    zs.add(round(z, 4))
        for curve in (self.top, self.bottom, self.belt):
            for z, _ in curve:
                if self.z0 < z < self.z1 and level < 2:
                    zs.add(round(z, 4))
        out = []
        for z in sorted(zs):
            if not out or z - out[-1] > (0.025, 0.06, 0.12)[level] or z == self.z1:
                out.append(z)
        return out

    def low(self, z):
        y = pchip(self.bottom, z)
        for az, ay, r in self.arches:
            if abs(z - az) < r:
                y = max(y, ay + math.sqrt(r * r - (z - az) ** 2))
        return y

    def half_ring(self, z, level):
        """From the middle of the floor, up the right side, to the middle of the roof."""
        top, low, w = pchip(self.top, z), self.low(z), pchip(self.wide, z)
        belt = min(pchip(self.belt, z), top - 0.035)
        rw = min(pchip(self.roof_wide, z), w - 0.02)
        s = min(self.soft, (top - low) / 4)
        sill = min(low + s, belt - 0.02)
        mid = self.shoulder if self.shoulder else low + (belt - low) * 0.62
        mid = max(sill + 0.005, min(mid, belt - 0.01))
        high = max(belt + 0.005, top - s)
        # How far up the glass house this section goes: on the hood there is none.
        t = min(1.0, max(0.0, (top - belt - 0.05) / 0.35))
        upper = w - 0.015 - (w - rw - 0.015) * t
        ring = [(0.0, min(low, belt - 0.03)), (w * 0.72, min(low, belt - 0.03)), (w - s * 0.6, low),
                (w - 0.012, sill), (w, mid), (w - 0.014, belt),
                (w - 0.014 - (w - 0.014 - upper) * 0.55 - self.tumble * t * 0.1, belt + (high - belt) * 0.55),
                (upper, high), (upper - s * 0.7, top - s * 0.18), (upper * 0.55, top - 0.004), (0.0, top)]
        if level == 2:
            ring = [ring[i] for i in (0, 2, 4, 5, 7, 10)]
        return ring

    def mesh(self, level, paint):
        """`paint(z, y, normal)` gives the colour and role of each face."""
        m = Mesh()
        zs = self.stations(level)
        rings = []
        for z in zs:
            half = self.half_ring(z, level)
            ring = [(x, y, z) for x, y in half]
            ring += [(-x, y, z) for x, y in reversed(half[1:-1])]
            rings.append(ring)

        def put(points, out):
            keep = []
            for p in points:
                if all((Vector(p) - Vector(q)).length > 1e-5 for q in keep):
                    keep.append(p)
            if len(keep) < 3:
                return
            pts = [Vector(p) for p in keep]
            n = Vector((0, 0, 0))
            for i, a in enumerate(pts):
                n += a.cross(pts[(i + 1) % len(pts)])
            if n.length < 1e-9:
                return
            n.normalize()
            if n.dot(out) < 0:
                pts.reverse()
                n = -n
            c = sum(pts, Vector()) / len(pts)
            colour, role = paint(c.z, c.y, n)
            m.face(pts, colour, role)

        for a, b in zip(rings, rings[1:]):
            size = len(a)
            for i in range(size):
                j = (i + 1) % size
                quad = [a[i], a[j], b[j], b[i]]
                mid = sum((Vector(p) for p in quad), Vector()) / 4
                axis = (pchip(self.top, mid.z) + self.low(mid.z)) / 2
                out = Vector((mid.x * 1.6, mid.y - axis, 0))
                if i in (0, size - 1):
                    out = Vector((0, -1, 0))
                put(quad, out)
        for ring, way in ((rings[0], -1), (rings[-1], 1)):
            n = len(ring)
            half = n // 2
            # Flat strips across, so that the colour can change with the height.
            for i in range(half):
                put([ring[i], ring[i + 1], ring[(n - i - 1) % n], ring[(n - i) % n]], Vector((0, 0, way)))
        return m


class Skin:
    """Lays flat drawings on a surface, seen from one side of the vehicle."""

    def __init__(self, mesh):
        bm = bmesh.new()
        made = [bm.verts.new(v) for v in mesh.verts]
        for f in mesh.faces:
            try:
                bm.faces.new([made[i] for i in f])
            except ValueError:
                pass
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        self.tree = BVHTree.FromBMesh(bm)
        bm.free()

    # view: (the 2D point to the place in space, the way into the vehicle)
    VIEWS = {"left": (lambda u, v: Vector((-20, v, u)), Vector((1, 0, 0))),
             "right": (lambda u, v: Vector((20, v, u)), Vector((-1, 0, 0))),
             "front": (lambda u, v: Vector((u, v, -30)), Vector((0, 0, 1))),
             "rear": (lambda u, v: Vector((u, v, 30)), Vector((0, 0, -1))),
             "top": (lambda u, v: Vector((v, 20, u)), Vector((0, -1, 0)))}

    def place(self, view, u, v, lift):
        start, way = self.VIEWS[view]
        hit, normal, _, _ = self.tree.ray_cast(start(u, v), way)
        if hit is None:
            return None
        return hit - way * lift

    def draw(self, mesh, view, outline, colour, role=FIXED, lift=0.006, step=0.14):
        """A filled polygon, cut fine enough to follow the surface."""
        pts = [Vector((u, v, 0)) for u, v in outline]
        tris = [[pts[i] for i in t] for t in tessellate_polygon([pts])]
        self.lay(mesh, view, tris, colour, role, lift, step)

    def lay(self, mesh, view, tris, colour, role, lift, step):
        way = self.VIEWS[view][1]
        stack = list(tris)
        done = []
        while stack:
            t = stack.pop()
            sides = [(t[(i + 1) % 3] - t[i]).length for i in range(3)]
            i = max(range(3), key=sides.__getitem__)
            if sides[i] <= step or len(done) + len(stack) > 4000:
                done.append(t)
                continue
            a, b, c = t[i], t[(i + 1) % 3], t[(i + 2) % 3]
            half = (a + b) / 2
            stack += [[a, half, c], [half, b, c]]
        for t in done:
            placed = [self.place(view, p.x, p.y, lift) for p in t]
            if any(p is None for p in placed):
                continue
            mesh.face(placed, colour, role, -way)

    def line(self, mesh, view, path, wide, colour, role=FIXED, lift=0.008, step=0.14):
        for (au, av), (bu, bv) in zip(path, path[1:]):
            d = Vector((bu - au, bv - av, 0))
            if d.length < 1e-6:
                continue
            d.normalize()
            n = Vector((-d.y, d.x, 0)) * wide / 2
            e = d * wide * 0.3
            a, b = Vector((au, av, 0)) - e, Vector((bu, bv, 0)) + e
            self.lay(mesh, view, [[a + n, b + n, b - n], [a + n, b - n, a - n]], colour, role, lift, step)

    def text(self, mesh, view, text, u, v, height, colour, role=FIXED, lift=0.012, width=None, bold=0.028,
             shear=0.0, step=None):
        """Letters centred at (u, v), read from outside the side `view` looks at."""
        curve = bpy.data.curves.new("t", "FONT")
        curve.body = text
        curve.align_x = curve.align_y = "CENTER"
        curve.size = height / 0.72
        curve.offset = bold * height
        curve.shear = shear
        curve.resolution_u = 2
        step = step or max(0.3, height * 2.5)
        obj = bpy.data.objects.new("t", curve)
        bpy.context.collection.objects.link(obj)
        bpy.context.view_layer.update()
        me = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        bpy.data.objects.remove(obj)
        me.calc_loop_triangles()
        xs = [p.co.x for p in me.vertices]
        squeeze = 1.0 if not width else min(1.0, width / (max(xs) - min(xs)))
        # Which way the reader's right hand points, along the 2D axis of the view.
        hand = {"left": 1, "right": -1, "front": -1, "rear": 1, "top": 1}[view]
        tris = [[Vector((u + hand * me.vertices[i].co.x * squeeze, v + me.vertices[i].co.y, 0))
                 for i in t.vertices] for t in me.loop_triangles]
        bpy.data.meshes.remove(me)
        self.lay(mesh, view, tris, colour, role, lift, step)


def wheel(radius, width, rim, level, spokes=5, cover=SILVER, deep=0.04):
    """A car or truck wheel around its hub, its face towards +x."""
    m = Mesh()
    n = (20, 12, 8)[level]
    h = width / 2
    tyre = [(-h, rim), (-h, radius - 0.04), (-h + 0.035, radius), (h - 0.035, radius), (h, radius - 0.04),
            (h, rim + 0.02), (h - 0.015, rim)]
    m.revolve(tyre, lambda i: ((26, 27, 31), TYRE), n)
    m.revolve([(-h, 0.001), (-h, rim)], lambda i: (DARK, TRIM), n)
    face = h - 0.015
    m.revolve([(face, rim), (face - 0.01, rim * 0.90)], lambda i: (cover, RIM), n)
    if level == 2:
        m.revolve([(face - 0.01, rim * 0.9), (face - 0.01, 0.001)], lambda i: (cover, RIM), n)
        return m
    m.revolve([(face - 0.01, rim * 0.90), (face - deep, rim * 0.86), (face - deep, 0.001)], lambda i: (DARK, TRIM), n)
    for s in range(spokes):
        a = math.tau * s / spokes
        d = Vector((0, math.cos(a), math.sin(a)))
        t = Vector((0, -math.sin(a), math.cos(a)))
        inner, outer = rim * 0.20, rim * 0.93
        for x0, x1 in ((face - deep, face - 0.004),):
            a0 = d * inner + t * rim * 0.11
            a1 = d * inner - t * rim * 0.11
            b0 = d * outer + t * rim * 0.15
            b1 = d * outer - t * rim * 0.15
            front = [Vector((x1, 0, 0)) + p for p in (a0, b0, b1, a1)]
            back = [Vector((x0, 0, 0)) + p for p in (a0, b0, b1, a1)]
            m.face(front, cover, RIM, (1, 0, 0))
            m.face([front[0], front[1], back[1], back[0]], cover, RIM, t)
            m.face([front[2], front[3], back[3], back[2]], cover, RIM, -t)
    m.revolve([(face - deep, rim * 0.24), (face + 0.008, rim * 0.19), (face + 0.012, 0.001)],
              lambda i: (cover, RIM), (12, 8, 8)[level])
    return m


# ------------------------------------------------------------------- Blender

def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def material():
    mat = bpy.data.materials.get("frota")
    if mat:
        return mat
    mat = bpy.data.materials.new("frota")
    mat.use_nodes = True
    attr = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    mat.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.35
    return mat


def bake_mesh(name, m, origin, height, sharp=38.0):
    """A Blender mesh around `origin`, smooth where its faces meet at a shallow angle."""
    o = Vector(origin)
    index = {}
    verts, remap = [], []
    for v in m.verts:
        key = (round(v.x, 4), round(v.y, 4), round(v.z, 4))
        if key not in index:
            index[key] = len(verts)
            p = v - o
            verts.append((p.x, -p.z, p.y))
        remap.append(index[key])
    faces, keep = [], []
    seen = set()
    for f, paint in zip(m.faces, m.paint):
        ids = []
        for i in f:
            if remap[i] not in ids:
                ids.append(remap[i])
        if len(ids) < 3 or frozenset(ids) in seen:
            continue
        seen.add(frozenset(ids))
        faces.append(ids)
        keep.append((paint, [m.verts[i] for i in f]))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    uvs = me.uv_layers.new(name="UVMap")
    col = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for poly, ((colour, role), _) in zip(me.polygons, keep):
        rgb = [srgb_to_linear(c / 255.0) for c in colour]
        for loop in poly.loop_indices:
            y = me.vertices[me.loops[loop].vertex_index].co.z + o.y
            # The exporter turns v upside down: the shader reads the height as it is.
            uvs.data[loop].uv = (role, 1.0 - min(1.0, max(0.0, y / height)))
            col.data[loop].color = (*rgb, 1.0)
    bm = bmesh.new()
    bm.from_mesh(me)
    for e in bm.edges:
        if len(e.link_faces) != 2 or e.calc_face_angle(0) > math.radians(sharp):
            e.smooth = False
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material())
    return me


class Node:
    def __init__(self, mesh=None, origin=(0, 0, 0), parent=None):
        self.mesh, self.origin, self.parent = mesh, Vector(origin), parent


def scene(nodes, height):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    made, data = {}, {}
    for name, node in nodes.items():
        me = None
        if node.mesh is not None:
            # Wheels share their mesh.
            key = (id(node.mesh), round(node.origin.y, 3))
            if key not in data:
                local = Mesh()
                if name.startswith("wheel"):
                    local.add(node.mesh, offset=node.origin)
                    data[key] = bake_mesh(name, local, node.origin, height)
                else:
                    data[key] = bake_mesh(name, node.mesh, node.origin, height)
            me = data[key]
        obj = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(obj)
        made[name] = obj
    for name, node in nodes.items():
        at = node.origin - (nodes[node.parent].origin if node.parent else Vector((0, 0, 0)))
        if node.parent:
            made[name].parent = made[node.parent]
        made[name].location = (at.x, -at.z, at.y)
        # Wheels on the left are the same wheel turned about.
        if name.startswith("wheel") and node.origin.x < -0.02:
            made[name].rotation_euler = (0, 0, math.pi)
    return made


def triangles():
    return sum(len(p.vertices) - 2 for o in bpy.context.scene.objects if o.type == "MESH" for p in o.data.polygons)


def publish(name, build, height, report_extra=None):
    """Exports the three levels, keeps the source of the first and draws the views."""
    os.makedirs(OUT, exist_ok=True)
    report = {"triangles": {}}
    for level, suffix in ((2, "_lod2"), (1, "_lod1"), (0, "")):
        nodes = build(level)
        scene(nodes, height)
        report["triangles"]["LOD%d" % level] = triangles()
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + suffix + ".glb"), export_format="GLB",
                                  export_yup=True, export_apply=False, export_materials="EXPORT",
                                  export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True,
                                  export_normals=True)
    pts = [o.matrix_world @ v.co for o in bpy.context.scene.objects if o.type == "MESH" for v in o.data.vertices]
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ v.co for o in bpy.context.scene.objects if o.type == "MESH" for v in o.data.vertices]
    report["size"] = {"width": round(max(p.x for p in pts) - min(p.x for p in pts), 3),
                      "height": round(max(p.z for p in pts), 3),
                      "length": round(max(p.y for p in pts) - min(p.y for p in pts), 3),
                      "lowest": round(min(p.z for p in pts), 3)}
    report.update(report_extra or {})
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, name + ".blend"), compress=True)
    backup = os.path.join(HERE, name + ".blend1")
    if os.path.exists(backup):
        os.remove(backup)
    if "--no-render" not in sys.argv:
        render(name, report["size"])
    print("RESULT", name, json.dumps(report))
    return report


def render(name, size):
    os.makedirs(SHOTS, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "VERTEX"
    sh.show_shadows = False
    sh.show_cavity = False
    sc.view_settings.view_transform = "Standard"
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.62, 0.66, 0.70)
    cam = bpy.data.cameras.new("c")
    eye = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(eye)
    sc.camera = eye
    big = max(size["length"], size["height"] * 1.65)
    centre = Vector((0, 0, size["height"] / 2))
    views = {"left": (-1, 0, 0.0), "right": (1, 0, 0.0), "front": (0, 1, 0.0), "rear": (0, -1, 0.0),
             "top": (0, -0.001, 1), "front45": (-0.75, 0.9, 0.45), "rear45": (0.75, -0.9, 0.45)}
    paths = []
    for view, d in views.items():
        d = Vector(d).normalized()
        ortho = view not in ("front45", "rear45")
        cam.type = "ORTHO" if ortho else "PERSP"
        cam.lens = 70
        cam.ortho_scale = big * 1.08
        eye.location = centre + d * (30 if ortho else big * 2.3)
        eye.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        if view == "top":
            eye.rotation_euler = (0, 0, math.radians(-90))
        sc.render.resolution_x, sc.render.resolution_y = 900, 560
        sc.render.filepath = os.path.join(SHOTS, "%s_%s.png" % (name, view))
        bpy.ops.render.render(write_still=True)
        paths.append(sc.render.filepath)
    # All of them on one sheet.
    tiles = []
    for p in paths:
        im = bpy.data.images.load(p)
        a = np.empty(900 * 560 * 4, dtype=np.float32)
        im.pixels.foreach_get(a)
        tiles.append(a.reshape(560, 900, 4))
    tiles.append(np.ones((560, 900, 4), dtype=np.float32))
    sheet = np.vstack([np.hstack(tiles[i:i + 2]) for i in (6, 4, 2, 0)])
    out = bpy.data.images.new("s", 1800, 2240, alpha=True)
    out.pixels.foreach_set(sheet.astype(np.float32).ravel())
    out.filepath_raw = os.path.join(SHOTS, name + "_sheet.png")
    out.file_format = "PNG"
    out.save()
