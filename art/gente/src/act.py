"""Poses the models with their clips.
  blender --background --python act.py -- check <people dir> names...      error table
  blender --background --python act.py -- bake <people dir> <name>          bone matrices of every clip
  blender --background --python act.py -- show <people dir> <name> <clip> <count> <out.png> [yaw]"""
import sys, os, pickle
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from motion import Person, STYLE, HEIGHT, FPS
from instinct import Beast, Bird

def performer(name, d):
    joints = d["joints"]
    fine, bones = d["levels"][0], d["bones"]
    def only(bone, least=.6):
        i = bones.index(bone)
        return ((fine["ids"][:, 0] == i) & (fine["w"] > least)) | ((fine["ids"][:, 1] == i) & (fine["w"] < 1 - least))
    if name in STYLE:
        sole = fine["p"][only("footL")] - np.asarray(joints["footL"]) if not STYLE[name].get("seated") else None
        staff = None
        if STYLE[name].get("cane") or STYLE[name].get("broom"):
            stick = fine["p"][only("prop")]
            staff = stick[stick[:, 1] < stick[:, 1].min() + .05] - np.asarray(joints["prop"])
        who = Person(joints, HEIGHT[name], sole=sole, staff=staff, **STYLE[name])
        who.name = name
        return who
    if name == "pigeon":
        return Bird(joints)
    return Beast(joints, name == "cat", dict(dog=.72, pup=.38, cat=.44)[name], fine["p"][only("hockL")] - np.asarray(joints["end:hockL"]), fine["p"][only("foreL")] - np.asarray(joints["end:foreL"]))

def silhouette(level, bones, parts):
    """Radius of the trunk or head around its own axis, by height and direction."""
    take = np.isin(level["ids"][:, 0], [bones.index(b) for b in parts]) & (level["w"] > .75) & np.isin(level["region"], (0, 8) if parts == ("head",) else (2, 3))
    p = level["p"][take]
    low, high = p[:, 1].min(), p[:, 1].max()
    axis = np.array([np.median(p[:, 0]), (p[:, 2].min() + p[:, 2].max()) / 2])
    row = np.clip(((p[:, 1] - low) / (high - low) * 12).astype(int), 0, 11)
    side = ((np.arctan2(p[:, 0] - axis[0], p[:, 2] - axis[1]) / (2 * np.pi) + .5) * 16).astype(int) % 16
    r = np.hypot(p[:, 0] - axis[0], p[:, 2] - axis[1])
    table = np.zeros((12, 16))
    for i in range(12):
        for j in range(16):
            hit = (np.abs(row - i) <= 0) & (side == j)
            table[i, j] = np.median(r[hit]) if hit.any() else 0
    return low, high, axis, table

def inside(shape, points):
    """How deep the points are inside that silhouette."""
    low, high, axis, table = shape
    ok = (points[:, 1] > low + .02) & (points[:, 1] < high - .02)
    if not ok.any():
        return 0.0
    p = points[ok]
    row = np.clip(((p[:, 1] - low) / (high - low) * 12).astype(int), 0, 11)
    side = ((np.arctan2(p[:, 0] - axis[0], p[:, 2] - axis[1]) / (2 * np.pi) + .5) * 16).astype(int) % 16
    return max(0.0, (table[row, side] - np.hypot(p[:, 0] - axis[0], p[:, 2] - axis[1])).max())

def matrices(pose, joints, bones):
    """Skinning matrices (bones, 3, 4)."""
    R, P = pose
    out = np.zeros((len(bones), 3, 4))
    for i, b in enumerate(bones):
        out[i, :, :3] = R[b]
        out[i, :, 3] = P[b] - R[b] @ joints[b]
    return out

def skin(level, m, normals=False):
    p = np.concatenate([level["p"], np.ones((len(level["p"]), 1))], 1)
    a, b, w = m[level["ids"][:, 0]], m[level["ids"][:, 1]], level["w"][:, None, None]
    mix = a * w + b * (1 - w)
    q = np.einsum("nij,nj->ni", mix, p)
    return (q, np.einsum("nij,nj->ni", mix[:, :, :3], level["n"])) if normals else q

def load(folder, name):
    with open(f"{folder}/{name}.pickle", "rb") as f:
        return pickle.load(f)

def check(folder, names):
    """Errors that the eye would catch: feet and props through the floor, skating, hands through the body, snaps."""
    print("%-9s %-8s %6s %6s %6s %6s %6s" % ("quem", "clipe", "afunda", "flutua", "desliza", "corpo", "salto"))
    for name in names:
        d = load(folder, name)
        bones = d["bones"]
        who = performer(name, d)
        joints = {k: np.asarray(v, dtype=np.float64) for k, v in d["joints"].items()}
        level = d["levels"][1]
        person = name in STYLE
        free = level["ids"][:, 0] >= (bones.index("prop") if person else 99)
        if person:
            trunk, skull = silhouette(level, bones, ("hips", "spine", "chest")), silhouette(level, bones, ("head",))
            hands = np.isin(level["ids"][:, 0], [bones.index("handL"), bones.index("handR")]) & (level["w"] > .9) & (level["region"] == 0)
        for clip, (frames, fps, loop, travel) in who.clips().items():
            verts = np.array([skin(level, matrices(p, joints, bones)) for p in frames])
            low = verts[..., 1].min(1)
            solid = np.isin(level["ids"][:, 0], [i for i, b in enumerate(bones) if b.startswith(("foot", "hock", "prop", "fore")) and (person or not b.startswith("foot") or name == "pigeon")]) & (level["w"] > .8)
            sink = max(0, -verts[:, solid, 1].min())
            hover = max(0, low.max()) if clip not in ("leap", "startle", "run") and not (name == "pigeon" and clip in ("angry", "scold")) else 0
            slip = 0
            if travel and not STYLE.get(name, {}).get("seated"):
                step = travel / len(frames)
                near = (verts[..., 1] < .007) & ~free & solid
                both = near & np.roll(near, -1, 0)
                move = np.roll(verts, -1, 0)[..., 2] - verts[..., 2] + step
                if both.any():
                    slip = np.percentile(np.abs(move[both]), 90) / step
            deep = 0
            if person:
                rest = np.concatenate([level["p"], np.ones((len(level["p"]), 1))], 1)
                for i, pose in enumerate(frames):
                    m = matrices(pose, joints, bones)
                    for shape, b in ((trunk, "spine"), (skull, "head")):
                        k = bones.index(b)
                        local = (verts[i][hands] - m[k, :, 3]) @ m[k, :, :3]
                        deep = max(deep, inside(shape, local))
            jump = np.sqrt((np.diff(verts, axis=0) ** 2).sum(-1)).max() * fps
            if loop:
                jump = max(jump, np.sqrt(((verts[0] - verts[-1]) ** 2)[~free].sum(-1)).max() * fps)
            print("%-9s %-8s %6.1f %6.1f %5.0f%% %6.1f %6.1f m/s" % (name, clip, sink * 100, hover * 100, slip * 100, deep * 100, jump))

def bake(folder, name):
    d = load(folder, name)
    joints = {k: np.asarray(v, dtype=np.float64) for k, v in d["joints"].items()}
    rows, table, seen = [], {}, {}
    for clip, (frames, fps, loop, travel) in performer(name, d).clips().items():
        if id(frames) not in seen:
            seen[id(frames)] = (len(rows), frames)
            rows += [matrices(p, joints, d["bones"]) for p in frames]
        table[clip] = [seen[id(frames)][0], len(frames), fps, int(loop), float(travel)]
    with open(f"{folder}/{name}.clips", "wb") as f:
        pickle.dump((np.array(rows, dtype=np.float16), table), f)
    print(name, "frames", len(rows))

def show_clip(folder, name, clip, count, out, yaw=0):
    import preview
    d = load(folder, name)
    who = performer(name, d)
    joints = {k: np.asarray(v, dtype=np.float64) for k, v in d["joints"].items()}
    frames, fps, loop, travel = who.clips()[clip]
    level = d["levels"][0]
    from sculpt import raster
    size = d["page"].shape[0]
    t = level["t"][:, ::-1]
    who_, _ = raster(t, level["uv"][t], size)
    region = np.zeros((size, size), dtype=int); region[who_ >= 0] = level["region"][t[who_[who_ >= 0]][:, 0]]
    rgb = preview.tint(d["page"], region, d["looks"][0])
    items = []
    for i in range(count):
        f = int(i * len(frames) / count) if loop else int(round(i * (len(frames) - 1) / (count - 1)))
        q, n = skin(level, matrices(frames[f], joints, d["bones"]), True)
        items.append(({**level, "p": q.astype(np.float32), "n": n.astype(np.float32)}, rgb))
    h = level["p"][:, 1].max()
    wide = .62 if name in STYLE else 1.5
    preview.show(items, out, size=(1500, 460 if name in STYLE else 330), turnings=(yaw,), spacing=h * wide, distance=h * wide * count * 1.62, target=(0, h * .52, 0), angle=0, lift=.05, lens=58)

if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    if a[0] == "check":
        check(a[1], a[2:])
    elif a[0] == "bake":
        bake(a[1], a[2])
    else:
        show_clip(a[1], a[2], a[3], int(a[4]), a[5], float(a[6]) if len(a) > 6 else 0)
