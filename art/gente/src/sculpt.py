"""Turns distance shapes into light, painted, weighted meshes. Runs inside Blender."""
import bpy, numpy as np, openvdb
from shape import norm
from figure import Ink, step

def bounds(f, lo, hi, coarse=0.03):
    axes = [np.arange(lo[i], hi[i] + coarse, coarse, dtype=np.float32) for i in range(3)]
    g = np.stack(np.meshgrid(*axes, indexing="ij"), -1).reshape(-1, 3)
    near = g[f(g) < coarse * 1.2]
    if not len(near):
        raise ValueError("empty shape")
    return near.min(0) - coarse, near.max(0) + coarse

def surface(f, lo, hi, voxel):
    """Only blocks that the surface may cross are evaluated in full."""
    a, b = bounds(f, lo, hi)
    B = 8
    n = (np.ceil((b - a) / voxel / B).astype(int)) * B
    half = B * voxel / 2
    axes = [a[i] + half - voxel / 2 + np.arange(n[i] // B, dtype=np.float32) * B * voxel for i in range(3)]
    c = np.stack(np.meshgrid(*axes, indexing="ij"), -1).reshape(-1, 3)
    far = f(c)
    d = np.broadcast_to((np.sign(far) * 4 * voxel).reshape(*(n // B), 1, 1, 1), (*(n // B), B, B, B)).astype(np.float32).copy().reshape(-1, B, B, B)
    near = np.nonzero(np.abs(far) < half * 1.75 + voxel * 4)[0]
    o = (np.arange(B, dtype=np.float32) - B / 2 + .5) * voxel
    cube = np.stack(np.meshgrid(o, o, o, indexing="ij"), -1).reshape(-1, 3)
    for i in range(0, len(near), 256):
        part = near[i:i + 256]
        d[part] = f((c[part][:, None] + cube).reshape(-1, 3)).reshape(-1, B, B, B)
    m = n // B
    d = d.reshape(m[0], m[1], m[2], B, B, B).transpose(0, 3, 1, 4, 2, 5).reshape(n)
    d = np.pad(d, 1, constant_values=4 * voxel)
    a = a - voxel
    grid = openvdb.FloatGrid(1.0)
    grid.copyFromArray(np.clip(d / voxel, -4, 4))
    points, tris, quads = grid.convertToPolygons(isovalue=0.0, adaptivity=0.0)
    if len(quads):
        tris = np.concatenate([tris.reshape(-1, 3), quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])
    return points.astype(np.float32) * voxel + a, tris.astype(np.int64)

def gradient(f, p, h=0.0015):
    g = np.stack([f(p + e) - f(p - e) for e in np.eye(3, dtype=np.float32) * h], -1)
    return g / np.maximum(norm(g), 1e-9)[:, None]

def to_mesh(name, p, t, uv=None):
    mesh = bpy.data.meshes.new(name)
    mesh.vertices.add(len(p)); mesh.vertices.foreach_set("co", p.astype(np.float32).ravel())
    mesh.loops.add(len(t) * 3); mesh.loops.foreach_set("vertex_index", t.astype(np.int32).ravel())
    mesh.polygons.add(len(t)); mesh.polygons.foreach_set("loop_start", np.arange(0, len(t) * 3, 3, dtype=np.int32))
    if uv is not None:
        mesh.uv_layers.new(name="uv").data.foreach_set("uv", uv.astype(np.float32).ravel())
    mesh.update(calc_edges=True)
    return mesh

def from_mesh(mesh):
    p = np.empty(len(mesh.vertices) * 3, dtype=np.float32); mesh.vertices.foreach_get("co", p)
    mesh.calc_loop_triangles()
    t = np.empty(len(mesh.loop_triangles) * 3, dtype=np.int32); mesh.loop_triangles.foreach_get("vertices", t)
    l = np.empty(len(mesh.loop_triangles) * 3, dtype=np.int32); mesh.loop_triangles.foreach_get("loops", l)
    uv = None
    if mesh.uv_layers:
        w = np.empty(len(mesh.loops) * 2, dtype=np.float32); mesh.uv_layers[0].data.foreach_get("uv", w)
        uv = w.reshape(-1, 2)[l].reshape(-1, 3, 2)
    return p.reshape(-1, 3), t.reshape(-1, 3), uv

def reduce(p, t, target, uv=None):
    if len(t) <= target:
        return p, t, uv
    mesh = to_mesh("tmp", p, t, None if uv is None else uv.reshape(-1, 2))
    ob = bpy.data.objects.new("tmp", mesh)
    bpy.context.scene.collection.objects.link(ob)
    mod = ob.modifiers.new("d", "DECIMATE")
    mod.ratio = target / len(t)
    mod.use_collapse_triangulate = True
    done = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    out = from_mesh(done)
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(mesh)
    return out

def orient(f, p, t):
    c = p[t].mean(1)
    n = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
    if (n * gradient(f, c)).sum(-1).mean() < 0:
        t = t[:, ::-1]
    return t

def project(p, t, angle=80):
    """Seam cutting by Blender; packing is done here to give the face more texels."""
    mesh = to_mesh("uv", p, t)
    ob = bpy.data.objects.new("uv", mesh)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=np.radians(angle), island_margin=0.0)
    bpy.ops.object.mode_set(mode="OBJECT")
    q, t2, uv = from_mesh(mesh)
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(mesh)
    return uv

def islands(t, uv):
    """Triangles joined by an edge with equal texture coordinates."""
    parent = np.arange(len(t))
    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    seen = {}
    keys = np.round(uv * 20000).astype(np.int64)
    for i in range(len(t)):
        corner = [(int(t[i, c]), int(keys[i, c, 0]), int(keys[i, c, 1])) for c in range(3)]
        for c in range(3):
            e = tuple(sorted((corner[c], corner[(c + 1) % 3])))
            if e in seen:
                a, b = root(i), root(seen[e])
                parent[a] = b
            else:
                seen[e] = i
    return np.array([root(i) for i in range(len(t))])

def pack(p, t, uv, density, size, pad=3):
    """Shelf packing at a fixed number of texels per metre, scaled to fill the page."""
    group = islands(t, uv)
    items = []
    for g in np.unique(group):
        sel = group == g
        w = uv[sel]
        area = np.abs(np.cross(p[t[sel, 1]] - p[t[sel, 0]], p[t[sel, 2]] - p[t[sel, 0]]))
        real = np.sqrt((area ** 2).sum(-1)).sum() / 2
        e1, e2 = w[:, 1] - w[:, 0], w[:, 2] - w[:, 0]
        flat = np.abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]).sum() / 2
        scale = np.sqrt(real / max(flat, 1e-12)) * density[sel].mean()
        # Lay the longer side down.
        best = min(np.radians(np.arange(0, 90, 7.5)), key=lambda a: np.prod(np.ptp((w @ np.array([[np.cos(a), -np.sin(a)], [np.sin(a), np.cos(a)]])).reshape(-1, 2), axis=0)))
        w = w @ np.array([[np.cos(best), -np.sin(best)], [np.sin(best), np.cos(best)]])
        if np.ptp(w[..., 1]) > np.ptp(w[..., 0]):
            w = w[..., ::-1] * np.array([1, -1])
        w = (w - w.reshape(-1, 2).min(0)) * scale
        items.append((sel, w, *w.reshape(-1, 2).max(0)))
    items.sort(key=lambda i: -i[3])
    def place(k):
        spots, x, y, shelf = [], pad, pad, 0
        for sel, w, a, b in items:
            a, b = a * k, b * k
            if x + a + pad > size:
                x, y, shelf = pad, y + shelf + pad * 2, 0
            if a + pad * 2 > size or y + b + pad > size:
                return None
            spots.append((x, y))
            x += a + pad * 2
            shelf = max(shelf, b)
        return spots
    lo, hi = 10.0, 6000.0
    for _ in range(30):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if place(mid) else (lo, mid)
    out = np.empty_like(uv)
    for (sel, w, a, b), (x, y) in zip(items, place(lo)):
        out[sel] = (w * lo + np.array([x, y])) / size
    return out, lo

def raster(t, uv, size):
    """For every covered texel: triangle index and barycentric weights."""
    who = np.full((size, size), -1, dtype=np.int32)
    bary = np.zeros((size, size, 3), dtype=np.float32)
    best = np.full((size, size), -9.0, dtype=np.float32)
    px = uv * size - 0.5
    for i, tri in enumerate(px):
        lo = np.maximum(np.floor(tri.min(0)).astype(int) - 2, 0)
        hi = np.minimum(np.ceil(tri.max(0)).astype(int) + 3, size)
        x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        a, b, c = tri
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-9:
            continue
        u = ((b[1] - c[1]) * (x - c[0]) + (c[0] - b[0]) * (y - c[1])) / den
        v = ((c[1] - a[1]) * (x - c[0]) + (a[0] - c[0]) * (y - c[1])) / den
        w = 1 - u - v
        # Distance outside the triangle in texels gives a two texel bleed.
        long = max(np.ptp(tri[:, 0]), np.ptp(tri[:, 1]), 1e-3)
        inside = np.minimum(np.minimum(u, v), w) * min(long, abs(den) / long)
        sub = np.s_[lo[1]:hi[1], lo[0]:hi[0]]
        take = (inside > -2.2) & (inside > best[sub])
        best[sub] = np.where(take, np.minimum(inside, 0), best[sub])
        who[sub] = np.where(take, i, who[sub])
        bary[sub] = np.where(take[..., None], np.stack([u, v, w], -1), bary[sub])
    return who, bary

def weigh(p, names, joints, bones, soft=0.028):
    """Two closest bones, blended around the joints."""
    ends = {"hips": "spine", "spine": "chest", "chest": "head", "armL": "foreL", "foreL": "handL", "armR": "foreR",
            "foreR": "handR", "thighL": "shinL", "shinL": "footL", "thighR": "shinR", "shinR": "footR"}
    d = []
    for b in names:
        a = joints[b]
        if "end:" + b in joints:
            e = joints["end:" + b]
        elif b == "head":
            e = a + np.array([0, .2, 0])
        elif b.startswith("hand"):
            e = a + (a - joints["fore" + b[-1]]) * .5
        elif b.startswith("foot"):
            e = a + np.array([0, -.04, .16])
        elif b in ends:
            e = joints[ends[b]]
        else:
            e = a
        ab = e - a
        s = np.clip((p - a) @ ab / max(1e-9, ab @ ab), 0, 1)
        d.append(norm(p - a - s[:, None] * ab))
    d = np.stack(d, 1)
    trunk = np.array([b in ("hips", "spine", "chest") for b in names])
    limb = np.array([b[:3] in ("arm", "for", "han") for b in names])
    if trunk.any() and limb.any() and "end:hockL" not in joints:
        # The trunk is thicker than an arm: without this the hem of a coat would follow the hand.
        d[:, trunk] -= abs(joints["armL"][0]) * .42
    order = np.argsort(d, 1)[:, :2]
    ids = np.array([bones.index(b) for b in names])
    if d.shape[1] == 1:
        return np.stack([ids[order[:, 0]]] * 2, 1), np.ones(len(p), dtype=np.float32)
    near = np.take_along_axis(d, order, 1)
    if trunk.any() and limb.any():
        soft = np.where(trunk[order[:, 0]] != trunk[order[:, 1]], max(soft, .055), soft)
    w = 0.5 + 0.5 * step(0, 1, (near[:, 1] - near[:, 0]) / soft)
    return ids[order], w.astype(np.float32)

class Piece:
    def __init__(s, name, shape, region, bones, tris, voxel=0.005, paint=None, density=1.0, soft=0.028, normals=None):
        s.name, s.shape, s.region, s.bones, s.tris = name, shape, region, bones, tris
        s.voxel, s.paint, s.density, s.soft, s.normals = voxel, paint, density, soft, normals

def assemble(pieces, joints, bones, size=512, lods=(1.0, 0.32, 0.09), lo=(-1.1, -0.05, -0.9), hi=(1.1, 2.2, 1.2)):
    P, T, piece_of, normals = [], [], [], []
    base = 0
    for i, piece in enumerate(pieces):
        p, t = surface(piece.shape, lo, hi, piece.voxel)
        t = orient(piece.shape, p, t)
        # What another layer covers can never be seen, only poke through when the body bends.
        hidden = np.zeros(len(p), dtype=bool)
        for j, other in enumerate(pieces):
            if j != i and len(p) and other.region in (2, 3, 4) and piece.region in (0, 2, 4):
                hidden |= other.shape(p) < -.007
        keep = ~hidden[t].all(1)
        if keep.sum() > 40:
            t = t[keep]
            used, inverse = np.unique(t, return_inverse=True)
            p, t = p[used], inverse.reshape(-1, 3)
        p, t, _ = reduce(p, t, piece.tris)
        P.append(p); T.append(t + base); piece_of.append(np.full(len(t), i))
        base += len(p)
    p, t, piece_of = np.concatenate(P), np.concatenate(T), np.concatenate(piece_of)
    uv = project(p, t)
    density = np.array([pieces[i].density for i in range(len(pieces))])[piece_of]
    uv, scale = pack(p, t, uv, density, size)
    # Paint every texel from its place on the body.
    who, bary = raster(t, uv, size)
    ys, xs = np.nonzero(who >= 0)
    tri = who[ys, xs]
    spot = (p[t[tri]] * bary[ys, xs][..., None]).sum(1).astype(np.float32)
    page = np.zeros((size, size, 4), dtype=np.float32)
    page[..., 0] = 0.5
    whole = lambda q: np.min([piece.shape(q) for piece in pieces], axis=0)
    out = np.zeros((len(spot), 4), dtype=np.float32)
    for i, piece in enumerate(pieces):
        sel = piece_of[tri] == i
        if not sel.any():
            continue
        q = spot[sel]
        n = gradient(piece.shape, q, 0.002)
        q = q - n * np.clip(piece.shape(q), -.01, .01)[:, None]
        ink = Ink(len(q))
        if piece.paint:
            piece.paint(ink, q, n)
        # Occlusion is smooth: sample one texel in four and share it.
        cy, cx = ys[sel] // 2, xs[sel] // 2
        _, pick, share = np.unique(cy * size + cx, return_index=True, return_inverse=True)
        shut = np.zeros(len(pick), dtype=np.float32)
        for h, w in ((.012, .30), (.03, .28), (.07, .24), (.15, .20)):
            shut += w * np.clip(1 - whole(q[pick] + n[pick] * h) / h, 0, 1)
        shut = shut[share.ravel()]
        light = 1.06 - .62 * np.clip(shut, 0, 1)
        out[sel] = np.stack([np.clip(ink.shade * light, 0, 2) / 2, ink.second, ink.accent, ink.warm], 1)
    page[ys, xs] = np.clip(out, 0, 1)
    levels = []
    q, u, v = p, t, uv
    lookup = piece_of
    for ratio in lods:
        if ratio < 1:
            q, u, v = reduce(p, t, int(len(t) * ratio), uv)
            # Decimation renumbers faces: find each face's piece by the nearest original.
            c, old = q[u].mean(1), p[t].mean(1)
            lookup = np.array([piece_of[np.argmin(((old - x) ** 2).sum(-1))] for x in c])
        # Merge equal corners into vertices.
        flat = u.ravel()
        key = np.concatenate([flat[:, None], np.repeat(lookup, 3)[:, None], np.round(v.reshape(-1, 2) * 8192).astype(np.int64)], 1)
        _, first, inverse = np.unique(key, axis=0, return_index=True, return_inverse=True)
        inverse = inverse.ravel()
        vp, vuv, vpiece = q[flat[first]], v.reshape(-1, 2)[first], np.repeat(lookup, 3)[first]
        n = np.zeros_like(vp); ids = np.zeros((len(vp), 2), dtype=np.int32); w = np.ones(len(vp), dtype=np.float32); region = np.zeros(len(vp), dtype=np.int32)
        for i, piece in enumerate(pieces):
            sel = vpiece == i
            if sel.any():
                n[sel] = gradient(piece.shape, vp[sel], 0.004)
                ids[sel], w[sel] = weigh(vp[sel], piece.bones, joints, bones, piece.soft)
                region[sel] = piece.region
        # Godot winds front faces clockwise.
        levels.append(dict(p=vp, n=n, uv=vuv, ids=ids, w=w, region=region, t=inverse.reshape(-1, 3)[:, ::-1]))
    return levels, page, scale
