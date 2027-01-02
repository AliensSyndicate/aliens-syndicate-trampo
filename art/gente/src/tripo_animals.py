"""The animals of the Tripo collection on the game's skeletons.
  blender --background --python tripo_animals.py -- <animals.glb> <out dir>
Shape, shading and painting are the ones of the model: the mesh is only made lighter
and each animal's piece of the texture is copied to its own page. Then
tripo_importer.gd puts them in world/crowd/cast.res and pages.png."""
import sys, os, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from sculpt import reduce, project, pack, raster, weigh
from instinct import Beast, Bird
from animals import BEAST, BIRD
from act import matrices

PAGE, STEP = 512, 57
LODS = (3600, 1100, 300)
# Rows of the collection from the top, each one from left to right.
GRID = [["golden", "bulldog", "shepherd", "jack", "sausage", "shiba"],
        ["stand", "peck", "rest", "front", "wings", "stand2"],
        ["orange", "siamese", "tuxedo", "calico", "grey", "sleep"]]
# name in the game -> (piece of the collection, height in metres)
DOGS = dict(dog=("shepherd", .74), dog_shiba=("shiba", .58), pup=("bulldog", .44), pup_jack=("jack", .46), pup_sausage=("sausage", .34))
CATS = dict(cat_orange=("orange", .42), cat_siamese=("siamese", .42), cat_calico=("calico", .40), cat_grey=("grey", .40), cat_sleep=("sleep", .19))
PIGEON_HEIGHT = .25
# The order matters: the four the game already had keep their places.
ORDER = ["dog", "pup", "cat", "pigeon", "dog_shiba", "pup_jack", "pup_sausage", "cat_orange", "cat_siamese", "cat_calico", "cat_grey", "cat_sleep"]

def read(path):
    """Triangles of the collection in the game's axes (y up), with uv, normals and the piece of each."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    ob = next(o for o in bpy.data.objects if o.type == "MESH")
    me = ob.data
    me.calc_loop_triangles()
    turn = lambda a: np.stack([a[..., 0], a[..., 2], -a[..., 1]], -1)
    world = np.array(ob.matrix_world)
    co = np.array([v.co for v in me.vertices]) @ world[:3, :3].T + world[:3, 3]
    t = np.array([tri.vertices for tri in me.loop_triangles])
    loops = np.array([tri.loops for tri in me.loop_triangles])
    uv = np.array([d.uv for d in me.uv_layers[0].data])[loops]
    normals = np.array([n.vector for n in me.corner_normals])[loops] @ world[:3, :3].T
    # Pieces: triangles that share a place belong together.
    _, welded = np.unique(np.round(co * 1e5).astype(np.int64), axis=0, return_inverse=True)
    wt = welded.ravel()[t]
    parent = np.arange(wt.max() + 1)
    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    for a, b, c in wt:
        x = root(a)
        parent[root(b)] = x
        parent[root(c)] = x
    group = np.array([root(a) for a in wt[:, 0]])
    p, n = turn(co), turn(normals)
    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
    ids, count = np.unique(group, return_counts=True)
    ids = ids[np.argsort(-count)][:18]
    centres = {g: p[t[group == g]].reshape(-1, 3).mean(0) for g in ids}
    rows = sorted(ids, key=lambda g: -centres[g][1])
    pieces = {}
    for r in range(3):
        for name, g in zip(GRID[r], sorted(rows[r * 6:r * 6 + 6], key=lambda g: centres[g][0])):
            sel = group == g
            used, local = np.unique(wt[sel], return_inverse=True)
            points = np.zeros((len(used), 3))
            points[local.ravel()] = p[t[sel]].reshape(-1, 3)
            pieces[name] = dict(p=points, t=local.reshape(-1, 3), uv=uv[sel], n=n[sel])
    image = next(i for i in bpy.data.images if i.size[0] > 0)
    w, h = image.size
    tex = np.empty(w * h * 4, dtype=np.float32)
    image.pixels.foreach_get(tex)
    return pieces, tex.reshape(h, w, 4)[..., :3]

def facing(p):
    """The turn that brings the animal's plane of symmetry to x = 0, head towards +z."""
    flat = p[:, [0, 2]] - (p[:, [0, 2]].min(0) + p[:, [0, 2]].max(0)) / 2
    pick = np.random.default_rng(1).choice(len(p), min(900, len(p)), replace=False)
    q = np.column_stack([flat[:, 0], p[:, 1], flat[:, 1]])[pick]
    def score(a):
        c, s = np.cos(a), np.sin(a)
        r = np.column_stack([c * q[:, 0] - s * q[:, 2], q[:, 1], s * q[:, 0] + c * q[:, 2]])
        r[:, 0] -= np.median(r[:, 0])
        m = r * np.array([-1, 1, 1])
        return np.sqrt(((m[:, None] - r[None]) ** 2).sum(-1).min(1)).mean()
    coarse = np.radians(np.arange(-90, 90, 3))
    best = min(coarse, key=score)
    best = min(best + np.radians(np.arange(-3, 3.1, .5)), key=score)
    c, s = np.cos(best), np.sin(best)
    z = s * flat[:, 0] + c * flat[:, 1]
    high = p[:, 1] > np.percentile(p[:, 1], 80)
    # The head is the high end; the collection was drawn looking at the viewer (+z).
    ahead = z[high].mean() - z.mean()
    if ahead < -.04 * np.ptp(p[:, 1]):
        best += np.pi
    return best

def stand(piece, height, yaw=None):
    p = piece["p"]
    yaw = facing(p) if yaw is None else yaw
    c, s = np.cos(yaw), np.sin(yaw)
    m = np.array([[c, 0, -s], [0, 1, 0], [s, 0, c]])
    p = p @ m.T
    n = piece["n"] @ m.T
    k = height / np.ptp(p[:, 1])
    # Middle of the body on x = 0, feet on the floor.
    mid = (p.min(0) + p.max(0)) / 2
    low = p[p[:, 1] < p[:, 1].min() + .25 * np.ptp(p[:, 1])]
    shift = np.array([(low[:, 0].min() + low[:, 0].max()) / 2, p[:, 1].min(), mid[2]])
    return dict(piece, p=(p - shift) * k, n=n), yaw

def skeleton(p):
    """Joints of a standing dog or cat, found from its paws and its head."""
    h, lo, hi = p[:, 1].max(), p[:, 2].min(), p[:, 2].max()
    paws = p[p[:, 1] < .07 * h]
    split = (paws[:, 2].min() + paws[:, 2].max()) / 2
    front, back = paws[paws[:, 2] > split], paws[paws[:, 2] <= split]
    fz, bz = front[:, 2].mean(), back[:, 2].mean()
    w = np.abs(paws[:, 0]).mean()
    top = p[p[:, 1] > .82 * h]
    head = np.array([0, top[:, 1].mean() - .06 * h, top[:, 2].mean()])
    long = fz - bz
    y = .52 * h if head[1] > .65 * h else .6 * h
    j = dict(hips=[0, y, bz + .05 * long], chest=[0, y + .02 * h, fz - .15 * long], neck=[0, y + .08 * h, fz + .02 * long], head=head)
    j["tail"] = [0, y + .08 * h, bz - .22 * long]
    rear = p[p[:, 2] < bz - .22 * long]
    tip = rear[np.argmax(rear[:, 1] - rear[:, 2])] if len(rear) else np.array([0, y, lo])
    ends = {}
    for n, m in (("L", 1), ("R", -1)):
        j["arm" + n] = [m * w, y - .03 * h, fz + .03 * long]
        j["fore" + n] = [m * w, y * .55, fz - .03 * long]
        ends["fore" + n] = [m * w, .03 * h, fz]
        j["thigh" + n] = [m * w, y, bz + .06 * long]
        j["shin" + n] = [m * w, y * .62, bz + .18 * long]
        j["hock" + n] = [m * w, y * .32, bz - .08 * long]
        ends["hock" + n] = [m * w, .03 * h, bz]
    j = {k: np.array(v, dtype=np.float64) for k, v in j.items()}
    j["tail2"] = j["tail"] + (tip - j["tail"]) * .45
    j.update({"end:" + a: np.array(b) for a, b in ends.items()})
    j["end:head"] = j["head"] + np.array([0, .02 * h, hi - head[2]])
    j["end:tail"] = j["tail2"]; j["end:tail2"] = tip; j["end:hips"] = (j["hips"] + j["chest"]) / 2
    j["end:chest"] = j["neck"]; j["end:neck"] = j["head"]
    for n in "LR":
        j["end:arm" + n] = j["fore" + n]; j["end:thigh" + n] = j["shin" + n]; j["end:shin" + n] = j["hock" + n]
    return j

def flesh(p, t, joints, h):
    """Two bones for each point: how far it is from each one's thickness, then evened
    out over the skin, so that nothing tears between the legs and the belly."""
    thick = dict(hips=.17, chest=.17, neck=.11, head=.17, tail=.035, tail2=.035, arm=.06, fore=.03, thigh=.08, shin=.035, hock=.028)
    mid = joints["hips"][1]
    d = np.empty((len(p), len(BEAST)))
    for i, b in enumerate(BEAST):
        a = joints[b]
        e = joints["end:" + b]
        ab = e - a
        u = np.clip((p - a) @ ab / max(1e-9, ab @ ab), 0, 1)
        kind = b if b in thick else b[:-1]
        d[:, i] = np.linalg.norm(p - a - u[:, None] * ab, axis=1) - thick[kind] * h
        if b[-1] in "LR":
            # A leg only moves what is on its side and below the body.
            side = 1 if b[-1] == "L" else -1
            d[:, i] += np.where((p[:, 0] * side < -.01 * h) | (p[:, 1] > mid + .04 * h), 10.0, 0.0)
            if kind in ("arm", "thigh"):
                d[:, i] += .8 * np.maximum(0, p[:, 1] - (mid - .1 * h))
    w = np.exp(-(d - d.min(1, keepdims=True)) / (.025 * h))
    w /= w.sum(1, keepdims=True)
    # Even out over the skin; the corners in one place count as one.
    _, one = np.unique(np.round(p * 1e4).astype(np.int64), axis=0, return_inverse=True)
    one = one.ravel()
    n = one.max() + 1
    merged = np.zeros((n, len(BEAST))); count = np.zeros(n)
    np.add.at(merged, one, w); np.add.at(count, one, 1)
    merged /= count[:, None]
    tri = one[t]
    edges = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
    edges = np.concatenate([edges, edges[:, ::-1]])
    degree = np.bincount(edges[:, 0], minlength=n)[:, None]
    for _ in range(7):
        total = np.zeros_like(merged)
        np.add.at(total, edges[:, 0], merged[edges[:, 1]])
        merged = .5 * merged + .5 * total / np.maximum(degree, 1)
    w = merged[one]
    order = np.argsort(-w, 1)[:, :2]
    best = np.take_along_axis(w, order, 1)
    return order.astype(np.int32), (best[:, 0] / np.maximum(best.sum(1), 1e-9)).astype(np.float32)

def lighter(piece, target):
    """The same shape with fewer triangles, keeping the shading of the original."""
    p, t, _ = reduce(piece["p"].astype(np.float32), piece["t"], target)
    tree = BVHTree.FromPolygons(piece["p"].tolist(), piece["t"].tolist())
    return p, t, tree

def sample(piece, tree, spots):
    """For each point, the nearest triangle of the original and its weights there."""
    face = np.empty(len(spots), dtype=np.int64)
    hit = np.empty((len(spots), 3))
    for i, s in enumerate(spots):
        at, _, f, _ = tree.find_nearest(Vector(s.tolist()))
        face[i], hit[i] = f, at
    a, b, c = (piece["p"][piece["t"][face, k]] for k in range(3))
    v0, v1, v2 = b - a, c - a, hit - a
    d00, d01, d11 = (v0 * v0).sum(1), (v0 * v1).sum(1), (v1 * v1).sum(1)
    d20, d21 = (v2 * v0).sum(1), (v2 * v1).sum(1)
    den = np.maximum(d00 * d11 - d01 * d01, 1e-18)
    v, w = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
    return face, np.clip(np.stack([1 - v - w, v, w], 1), 0, 1)

def mesh(piece, tex, size, rigger, targets=LODS):
    """Levels of detail and painted page of one piece. rigger(points) -> bone ids and weights."""
    levels, page = [], None
    built = [lighter(piece, n) for n in targets]
    uvs = []
    for i, (p, t, tree) in enumerate(built):
        corners = p[t]
        inner = corners * .8 + corners.mean(1, keepdims=True) * .2
        face, bary = sample(piece, tree, inner.reshape(-1, 3))
        normal = (piece["n"][face] * bary[..., None]).sum(1)
        normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
        uvs.append((p, t, tree, normal))
    # One page for the three levels: they are unwrapped together.
    P = np.concatenate([u[0] for u in uvs])
    base = np.cumsum([0] + [len(u[0]) for u in uvs])
    T = np.concatenate([u[1] + base[i] for i, u in enumerate(uvs)])
    level_of = np.concatenate([np.full(len(u[1]), i) for i, u in enumerate(uvs)])
    uv = project(P.astype(np.float32), T, 66)
    density = np.array([1.0, .45, .25])[level_of]
    uv, _ = pack(P, T, uv, density, size, 2)
    who, bary = raster(T, uv, size)
    ys, xs = np.nonzero(who >= 0)
    tri = who[ys, xs]
    b = np.clip(bary[ys, xs], 0, 1); b /= b.sum(1, keepdims=True)
    spots = (P[T[tri]] * b[..., None]).sum(1)
    face, w = sample(piece, built[0][2], spots)
    at = (piece["uv"][face] * w[..., None]).sum(1)
    th, tw = tex.shape[:2]
    colour = tex[np.clip((at[:, 1] % 1) * th, 0, th - 1).astype(int), np.clip((at[:, 0] % 1) * tw, 0, tw - 1).astype(int)]
    page = np.zeros((size, size, 4), dtype=np.float32)
    # living.gdshader squares these back into the linear colour of the model.
    page[ys, xs, :3] = colour ** 1.1
    used = who >= 0
    for _ in range(8):
        total, count = np.zeros((size, size, 3), dtype=np.float32), np.zeros((size, size), dtype=np.float32)
        for d in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            near = np.roll(used, d, (0, 1))
            total += np.roll(page[..., :3], d, (0, 1)) * near[..., None]; count += near
        new = ~used & (count > 0)
        page[..., :3][new] = total[new] / count[new][:, None]
        used |= new
    for i, (p, t, tree, normal) in enumerate(uvs):
        corner_uv = uv[level_of == i].reshape(-1, 2)
        ids, weight = rigger(p, t)
        key = np.column_stack([t.ravel(), np.round(corner_uv * 8192), np.round(normal * 24)]).astype(np.int64)
        _, first, inverse = np.unique(key, axis=0, return_index=True, return_inverse=True)
        v = t.ravel()[first]
        levels.append(dict(p=p[v], n=normal[first], uv=corner_uv[first], ids=ids[v], w=weight[v], t=inverse.reshape(-1, 3)[:, ::-1]))
    return levels, page

def whole(bone):
    return lambda p, t=None: (np.full((len(p), 2), bone, dtype=np.int32), np.ones(len(p), dtype=np.float32))

def frames_of(pose, joints, bones):
    return matrices(pose, joints, bones)

def keep_tail(who, joints):
    """The movements lower a tail drawn upright. One drawn hanging stays as it is."""
    if joints["end:tail2"][1] > joints["tail"][1]:
        return
    solve = who.solve
    who.solve = lambda c: solve({**c, **{k: max(0.0, c.get(k, 0.0)) for k in ("tail.rx", "tail2.rx")}})

def dog(piece, tex, stride):
    joints = skeleton(piece["p"])
    levels, page = mesh(piece, tex, PAGE, lambda p, t: flesh(p, t, joints, piece["p"][:, 1].max()))
    h = piece["p"][:, 1].max()
    who = Beast(joints, False, stride)
    # The movements were measured on an animal with legs of .42; these are scaled by its own.
    who.k = joints["thighL"][1] / .42
    keep_tail(who, joints)
    rows, table, seen = [], {}, {}
    for clip, (poses, fps, loop, travel) in who.clips().items():
        if id(poses) not in seen:
            seen[id(poses)] = len(rows)
            rows += [matrices(p, joints, BEAST) for p in poses]
        table[clip] = [seen[id(poses)], len(poses), fps, int(loop), float(travel)]
    return levels, page, np.array(rows), table

def rigid(height, up=0.0, pitch=0.0, squash=0.0, yaw=0.0, forward=0.0):
    """One matrix that moves a whole animal around a point at its middle."""
    a, b = np.radians(pitch), np.radians(yaw)
    rx = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    ry = np.array([[np.cos(b), 0, np.sin(b)], [0, 1, 0], [-np.sin(b), 0, np.cos(b)]])
    R = ry @ rx @ np.diag([1 + squash * .5, 1 - squash, 1 + squash * .5])
    pivot = np.array([0, height * .35, 0])
    flat = rx @ np.diag([1, 1 - squash, 1])
    at = pivot - R @ pivot + np.array([0, up, forward]) if pitch else np.array([0, up, forward])
    return np.column_stack([R, at])

# Landmarks of each drawn cat, in units of its height (x left, y up, z ahead): where the
# head begins, the centre line of the tail and where the legs turn.
SITTING = dict(neck=.62, head=(0, .64, .14), front=(.08, .42, .10), hind=(.13, .30, -.12))
POSES = dict(
    orange=dict(SITTING, tail=[(-.03, .06, -.27), (.12, .06, -.33), (.27, .06, -.18), (.29, .06, .03), (.17, .06, .17)]),
    siamese=dict(SITTING, tail=[(-.09, .06, -.30), (.09, .06, -.35), (.25, .06, -.21), (.26, .06, 0)]),
    grey=dict(SITTING, neck=.61, tail=[(-.03, .06, -.33), (.15, .06, -.39), (.29, .06, -.24), (.27, .06, .06)]),
    calico=dict(head=(0, .42, .20), front=(.09, .30, .16), hind=(.11, .46, -.32), tail=[(0, .55, -.38), (0, .70, -.50), (0, .88, -.52), (0, 1.0, -.40)]),
    sleep=dict(head=(.04, .40, .36), front=(.12, .24, .34), hind=None, tail=[(.15, .16, -.09), (.36, .14, -.15), (.48, .14, -.48), (.24, .14, -.78)]))
# The bones of a drawn cat.
BODY, HEAD, TAIL, TIP, PAW_L, PAW_R, HIND_L, HIND_R, EAR_L, EAR_R = range(10)

def parts(q, kind, h):
    """Two bones and the share of the first for each point of a drawn cat."""
    c = POSES[kind]
    u = q / h
    ids = np.zeros((len(q), 2), dtype=np.int32)
    w = np.ones(len(q), dtype=np.float32)
    def give(bone, share, other=BODY):
        on = share > 0
        ids[on, 0], ids[on, 1] = bone, other
        w[on] = np.clip(share[on], 0, 1)
    x, y, z = u[:, 0], u[:, 1], u[:, 2]
    ramp = lambda v: np.clip(v, 0, 1)
    if kind == "calico":
        for bone, side in ((PAW_L, 1), (PAW_R, -1)):
            give(bone, ramp((z - .14) / .14) * ramp((.24 - y) / .08) * (x * side >= 0))
        for bone, side in ((HIND_L, 1), (HIND_R, -1)):
            give(bone, ramp((.44 - y) / .18) * (z < -.18) * (x * side >= 0))
        head = ramp((z - .16) / .12) * ramp((y - .22) / .08)
        top = .70
    elif kind == "sleep":
        for bone, side in ((PAW_L, 1), (PAW_R, -1)):
            give(bone, ramp((z - .34) / .16) * ramp((.24 - y) / .08) * (x * side >= 0))
        away = np.linalg.norm(u - np.array([.04, .55, .52]), axis=1)
        head = ramp((.52 - away) / .14) * ramp((y - .14) / .1)
        top = .80
    else:
        for bone, side in ((PAW_L, 1), (PAW_R, -1)):
            give(bone, ramp((.44 - y) / .34) * ramp((z - .02) / .06) * (np.abs(x) < .21) * (x * side >= 0))
        for bone, side in ((HIND_L, 1), (HIND_R, -1)):
            give(bone, .8 * ramp((.42 - y) / .2) * (z < 0) * (x * side > .07))
        head = ramp((y - c["neck"] + .04) / .1)
        top = .90
    give(HEAD, head)
    # Ears: the highest points of the head, one on each side.
    mid = c["head"][0]
    for bone, side in ((EAR_L, 1), (EAR_R, -1)):
        give(bone, ramp((y - top) / .05) * (head > .9) * ((x - mid) * side > .04), HEAD)
    # The tail: what lies along its line.
    line = np.array(c["tail"])
    length = np.linalg.norm(np.diff(line, axis=0), axis=1)
    start = np.concatenate([[0], np.cumsum(length)])
    near, along = np.full(len(q), 9.0), np.zeros(len(q))
    for i in range(len(length)):
        ab = line[i + 1] - line[i]
        t = np.clip((u - line[i]) @ ab / (ab @ ab), 0, 1)
        d = np.linalg.norm(u - line[i] - t[:, None] * ab, axis=1)
        better = d < near
        near[better], along[better] = d[better], (start[i] + t[better] * length[i]) / start[-1]
    tail = near < (.16 if kind == "sleep" else .11)
    tail &= (u[:, 1] < .42) if kind == "sleep" else (u[:, 1] < .15) if kind != "calico" else (u[:, 2] < -.34)
    give(TAIL, np.where(tail, ramp(along / .2), 0))
    tip = ramp((along - .45) / .2)
    on = tail & (tip > 0)
    ids[on, 0], ids[on, 1], w[on] = TIP, TAIL, tip[on]
    return ids, w

def about(point, yaw=0.0, pitch=0.0, roll=0.0, lift=(0, 0, 0), size=(1, 1, 1)):
    """A turn around a point, as a 4x4 matrix."""
    a, b, c = np.radians([pitch, yaw, roll])
    rx = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    ry = np.array([[np.cos(b), 0, np.sin(b)], [0, 1, 0], [-np.sin(b), 0, np.cos(b)]])
    rz = np.array([[np.cos(c), -np.sin(c), 0], [np.sin(c), np.cos(c), 0], [0, 0, 1]])
    m = np.eye(4)
    m[:3, :3] = ry @ rx @ rz @ np.diag(size)
    m[:3, 3] = np.asarray(point) - m[:3, :3] @ point + lift
    return m

def posed(kind, h, s):
    """The matrices of every bone for one moment, from the values in s."""
    c = POSES[kind]
    g = lambda n: s.get(n, 0.0)
    at = lambda p: np.array(p, dtype=np.float64) * h
    squash = g("squash")
    body = about(at((0, .3, 0)), pitch=g("pitch"), lift=(0, g("up") * h, 0))
    # Breathing swells the body from the floor.
    body = body @ about(at((0, 0, 0)), size=(1 + squash * .6, 1 + squash, 1 + squash * .6))
    m = [body] * 10
    m[HEAD] = body @ about(at(c["head"]), yaw=g("head.yaw"), pitch=g("head.pitch"), roll=g("head.roll"))
    line = c["tail"]
    up = kind == "calico"
    turn_ = lambda p, a: about(at(p), roll=a) if up else about(at(p), yaw=a)
    m[TAIL] = body @ turn_(line[0], g("tail"))
    m[TIP] = m[TAIL] @ turn_(line[len(line) // 2], g("tip"))
    for bone, key, joint, side in ((PAW_L, "front", "front", 1), (PAW_R, "front", "front", -1), (HIND_L, "hind", "hind", 1), (HIND_R, "hind", "hind", -1)):
        if c[joint] is not None:
            p = (c[joint][0] * side, c[joint][1], c[joint][2])
            name = key + ("L" if side > 0 else "R")
            m[bone] = body @ about(at(p), pitch=g(name), lift=(0, g(name + ".up") * h, 0))
    for bone, name, side in ((EAR_L, "earL", 1), (EAR_R, "earR", -1)):
        m[bone] = m[HEAD] @ about(at((c["head"][0] + .1 * side, c["head"][1] + .2, c["head"][2])), roll=g(name) * side, pitch=-g(name))
    return np.array([x[:3] for x in m])

def drawn_cat(piece, tex, kind):
    """A cat drawn sitting, stretching or asleep: head, ears, tail and paws move."""
    h = piece["p"][:, 1].max()
    levels, page = mesh(piece, tex, PAGE, lambda q, t: parts(q, kind, h))
    rows, table = [], {}
    tau = 2 * np.pi
    def add(names, seconds, fps, loop, travel, f):
        n = int(round(seconds * fps))
        for name in names:
            table[name] = [len(rows), n, fps, int(loop), float(travel)]
        rows.extend(posed(kind, h, f(i / n)) for i in range(n))
    # 0 to 1 and back, between a and b of the clip, with soft ends.
    def during(u, a, b, edge=.08):
        s = np.clip(min((u - a) / edge, (b - u) / edge), 0, 1)
        return float(s * s * (3 - 2 * s))
    twitch = lambda u, at: during(u, at, at + .045, .02)
    asleep = kind == "sleep"
    def idle(u):
        s = {"squash": (.035 if asleep else .018) * np.sin(tau * u * 2), "earL": 22 * twitch(u, .22), "earR": 22 * twitch(u, .68),
             "tip": (12 if asleep else 24) * np.sin(tau * u * 2 - .9) * (during(u, .35, .75, .15) if asleep else 1)}
        if asleep:
            s["head.pitch"] = 2 * np.sin(tau * u * 2 - .6)
        else:
            s.update({"tail": 12 * np.sin(tau * u * 2), "head.yaw": 30 * during(u, .08, .40) - 30 * during(u, .52, .86), "head.pitch": 2 * np.sin(tau * u * 3), "head.roll": 9 * during(u, .60, .80)})
        return s
    def wait(u):
        if asleep:
            # Wakes, looks around and goes back to sleep.
            up = during(u, .25, .75, .15)
            return {"squash": .03 * np.sin(tau * u * 2), "head.pitch": -26 * up, "head.yaw": 22 * up * np.sin(tau * u * 2), "earL": 14 * twitch(u, .3), "tip": 14 * np.sin(tau * u * 3) * up}
        # Washes a paw: it comes up to the face and the head goes down to it.
        wash = during(u, .2, .7, .1)
        lick = np.sin(tau * u * 14) * wash
        return {"squash": .015 * np.sin(tau * u * 2), "frontL": -24 * wash, "frontL.up": .025 * wash, "head.pitch": 24 * wash + 7 * lick, "head.yaw": -14 * wash + 20 * during(u, .78, .95),
                "tail": 10 * np.sin(tau * u * 2), "tip": 20 * np.sin(tau * u * 4), "earR": 18 * twitch(u, .85)}
    def step(u, swing, high):
        a = tau * u
        s = {"up": high * abs(np.sin(a)), "pitch": 4 * np.sin(a * 2), "head.pitch": -4 * np.sin(a * 2 - .8), "tail": 16 * np.sin(a), "tip": 24 * np.sin(a - 1.0)}
        for name, phase in (("frontL", 0), ("frontR", np.pi), ("hindL", np.pi), ("hindR", 0)):
            s[name] = swing * np.sin(a + phase)
            s[name + ".up"] = .03 * max(0, np.cos(a + phase))
        return s
    def run(u):
        a = tau * u
        return {"up": .18 * max(0, np.sin(a)), "pitch": -13 * np.cos(a), "frontL": -18 * np.sin(a + .5), "frontR": -18 * np.sin(a + .3), "hindL": 22 * np.sin(a), "hindR": 22 * np.sin(a - .2),
                "head.pitch": 9 * np.cos(a), "tail": 14 * np.sin(a), "tip": 22 * np.sin(a - 1), "earL": 12, "earR": 12}
    def fright(u):
        j = np.sin(np.pi * min(1, u * 1.5))
        return {"up": .12 * j, "squash": .07 * j, "pitch": -12 * j, "frontL": -14 * j, "frontR": -11 * j, "head.pitch": -14 * j, "tail": 26 * j, "tip": 30 * j * np.sin(tau * u * 3), "earL": 24 * j, "earR": 24 * j}
    add(["idle"], 5.0, 24, True, 0, idle)
    add(["wait", "talk"], 6.0, 24, True, 0, wait)
    add(["walk"], .6, 30, True, .44, lambda u: step(u, 11 if kind != "calico" else 20, .05))
    add(["run", "leap"], .4, 30, True, 1.01, run)
    add(["startle", "angry", "scold"], .5, 30, False, 0, fright)
    return levels, page, np.array(rows), table

def pigeon(pieces, tex):
    """One drawing, the standing bird, for every pigeon and every movement."""
    up, _ = stand(pieces["stand"], PIGEON_HEIGHT)
    H = PIGEON_HEIGHT
    p = up["p"]
    feet = p[p[:, 1] < .06 * H]
    fz, fx = feet[:, 2].mean(), np.abs(feet[:, 0]).mean()
    top = p[p[:, 1] > .82 * H]
    head = np.array([0, top[:, 1].mean() - .03 * H, top[:, 2].mean()])
    body = p[(p[:, 1] > .3 * H) & (p[:, 1] < .65 * H)]
    half = np.abs(body[:, 0]).max()
    j = dict(hips=[0, .45 * H, fz], neck=[0, .62 * H, head[2] - .06 * H], head=head, tail=[0, .42 * H, fz - .35 * H])
    for n, m in (("L", 1), ("R", -1)):
        j["wing" + n] = [m * .6 * half, .6 * H, fz]; j["tip" + n] = [m * .7 * half, .45 * H, fz - .3 * H]
        j["leg" + n] = [m * fx, .3 * H, fz]; j["foot" + n] = [m * fx, .04 * H, fz]
        j["end:leg" + n] = j["foot" + n]; j["end:foot" + n] = [m * fx, .02 * H, fz + .1 * H]
    j.update({"end:hips": [0, .45 * H, fz - .2 * H], "end:neck": head, "end:head": head + np.array([0, 0, .16 * H]), "end:tail": [0, .35 * H, p[:, 2].min()]})
    j = {k: np.array(v, dtype=np.float64) for k, v in j.items()}
    legs = ["legL", "footL", "legR", "footR"]
    def rigger(q, t):
        ids, w = weigh(q, ["hips", "neck", "head", "tail"], j, BIRD, .03)
        # The wings are the sides of the body; they open from there.
        side = np.clip((np.abs(q[:, 0]) - .55 * half) / (.3 * half), 0, 1)
        side *= (q[:, 1] > .3 * H) & (q[:, 1] < .72 * H) & (q[:, 2] < j["neck"][2]) & (q[:, 2] > fz - .22 * H)
        wing = np.where(q[:, 0] > 0, BIRD.index("wingL"), BIRD.index("wingR"))
        on = side > 0
        ids[on] = np.stack([wing[on], np.zeros(on.sum(), dtype=np.int64)], 1)
        w[on] = side[on]
        low = (q[:, 1] < .2 * H) & (np.abs(q[:, 2] - fz) < .24 * H)
        li, lw = weigh(q, legs, j, BIRD, .02)
        ids[low], w[low] = li[low], lw[low]
        return ids, w
    levels, page = mesh(up, tex, PAGE, rigger, (1300, 450, 150))
    who = Bird(j)
    joints = {b: j[b] for b in BIRD}
    rows, table, seen = [], {}, {}
    for clip, (poses, fps, loop, travel) in who.clips().items():
        flying = clip in ("startle", "leap", "angry", "scold")
        if id(poses) not in seen:
            seen[id(poses)] = len(rows)
            for i, pose in enumerate(poses):
                m = matrices(pose, joints, BIRD)
                beat = np.sin(2 * np.pi * i / len(poses))
                lift = 80 + 40 * beat if clip in ("startle", "leap") else 88 + 4 * beat
                for n, side in (("L", 1), ("R", -1)):
                    # Closed, the wing goes with the body; flying, it swings out on its shoulder.
                    M = np.vstack([m[0], [0, 0, 0, 1]])
                    if flying:
                        a = np.radians(lift) * side
                        R = np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]])
                        turn_ = np.eye(4)
                        turn_[:3, :3] = R @ np.diag([1, 1.7, 1])
                        turn_[:3, 3] = j["wing" + n] - turn_[:3, :3] @ j["wing" + n]
                        M = M @ turn_
                    m[BIRD.index("wing" + n)] = m[BIRD.index("tip" + n)] = M[:3]
                rows.append(m)
        table[clip] = [seen[id(poses)], len(poses), fps, int(loop), float(travel)]
    return levels, page, np.array(rows), table

def main():
    src, out = sys.argv[sys.argv.index("--") + 1:][:2]
    os.makedirs(out, exist_ok=True)
    pieces, tex = read(src)
    built = {}
    for name, (which, height) in DOGS.items():
        piece, yaw = stand(pieces[which], height)
        print(name, "yaw", round(np.degrees(yaw)))
        built[name] = dog(piece, tex, .72 if name.startswith("dog") else .38)
    walker, yaw = stand(pieces["tuxedo"], .42)
    print("cat yaw", round(np.degrees(yaw)))
    levels, page, rows, table = dog_as_cat(walker, tex)
    built["cat"] = (levels, page, rows, table)
    for name, (which, height) in CATS.items():
        # The stretching cat holds its tail up, which passes for a head: it is turned back.
        piece, yaw = stand(pieces[which], height, facing(pieces[which]["p"]) + np.pi if which == "calico" else None)
        print(name, "yaw", round(np.degrees(yaw)))
        built[name] = drawn_cat(piece, tex, which)
    built["pigeon"] = pigeon(pieces, tex)
    blob, info = bytearray(), []
    def put(a):
        at = len(blob); blob.extend(a.tobytes()); return [at, a.size]
    frames, first = [], 0
    for name in ORDER:
        levels, page, rows, table = built[name]
        meshes = []
        for level in levels:
            n = len(level["p"])
            paint = np.column_stack([level["ids"][:, 0], level["ids"][:, 1], np.round(level["w"] * 255), np.full(n, 8)]).astype(np.uint8)
            meshes.append(dict(p=put(level["p"].astype(np.float32)), n=put(level["n"].astype(np.float32)), uv=put(level["uv"].astype(np.float32)), c=put(paint), t=put(level["t"].astype(np.int32))))
        wide = np.zeros((len(rows), STEP, 4), dtype=np.float16)
        wide[:, :rows.shape[1] * 3] = rows.reshape(len(rows), -1, 4)
        frames.append(wide)
        info.append(dict(name=name, meshes=meshes, height=float(levels[0]["p"][:, 1].max()), page=put(np.round(np.clip(page, 0, 1) * 255).astype(np.uint8)), frames=len(rows),
                         clips={c: [first + a[0], *a[1:]] for c, a in table.items()}))
        first += len(rows)
        print(name, "tris", [len(l["t"]) for l in levels], "frames", len(rows))
    head = dict(types=info, frames=put(np.concatenate(frames)), page=PAGE, step=STEP)
    open(f"{out}/animals.bin", "wb").write(blob)
    json.dump(head, open(f"{out}/animals.json", "w"))

def dog_as_cat(piece, tex):
    """The walking cat: the skeleton of the dogs with a cat's manners."""
    joints = skeleton(piece["p"])
    levels, page = mesh(piece, tex, PAGE, lambda p, t: flesh(p, t, joints, piece["p"][:, 1].max()))
    who = Beast(joints, True, .44)
    who.k = joints["thighL"][1] / .42
    keep_tail(who, joints)
    rows, table, seen = [], {}, {}
    for clip, (poses, fps, loop, travel) in who.clips().items():
        if clip in ("idle", "wait", "talk"):
            # It was drawn on its feet: it waits so, with the head and the tail alive.
            poses, key = who.stand(), "stand"
        else:
            key = id(poses)
        if key not in seen:
            seen[key] = len(rows)
            rows += [matrices(p, joints, BEAST) for p in poses]
        table[clip] = [seen[key], len(poses), fps, int(loop), float(travel)]
    return levels, page, np.array(rows), table

if __name__ == "__main__":
    main()
