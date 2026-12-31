"""Turns a VRoid Studio model into a member of the cast, in the same format as one.py,
so that act.py, pack.py, importer.gd and the shader take it as any other person:

  blender --background --python vroid.py -- <role> <model.vrm> <out dir>

The model keeps its own body, face, hair and clothes. It gets the game's 19 bones,
the role's height and colour table, and its pictures become the page channels of the
shader (light, second colour, accent, warmth). Export from VRoid Studio with VRM 0.0
and Materials "Default": the material names say what each surface is."""
import sys, os, json, struct, math, pickle
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import bpy
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
from figure import BONES, SKIN, HAIR, TOP, COAT, LEGS, SHOES
from sculpt import raster, assemble, surface
from preview import hexa, tint, show
import modular

SIZE = 1024
# Bags, hats, glasses, tools and the wheelchair: the same pieces cast.py gives each role.
ACCESSORIES = ("straw", "beret", "beanie", "cap", "helmet", "glasses", "bag", "belt", "tie", "backpack", "tote", "sling", "cane",
               "broom", "phones", "pouch", "crate", "guitar", "chair", "wheelL", "wheelR")
ON_HEAD = ("straw", "beret", "beanie", "cap", "helmet", "glasses")
# How far above the top of the hair the top of each hat ends up, in metres.
HATS = dict(straw=.028, beret=.012, beanie=.012, cap=.016)
# VRoid draws every body from the same mould: width of the trunk and size of the head.
GIRTH = dict(uncle=1.34, grandma=1.2, cook=1.1, runner=1.06, sweeper=1.06, grandpa=1.05, police=1.05, policewoman=1.02, girl=1.08, boy=1.05,
             skater=.94, student=.95, musician=.95)
HEAD = dict(boy=1.22, girl=1.24, student=1.03, grandma=1.03)
# Triangles of each level of detail.
BUDGET = (6400, 2100, 480)
# The face has its own, so that its shape survives up close.
FACE = dict(face=(2600, 700, 120), eyes=(200, 80, 24))
# Where each kind of surface is painted on the page: x, y, width, height in quarters.
TILES = dict(face=(0, 0, 2, 2), hair=(2, 0, 2, 2), top=(0, 2, 2, 1), legs=(2, 2, 2, 1), skin=(0, 3, 1, 1), gear=(1, 3, 1, 1), shoes=(2, 3, 1, 1), eyes=(3, 3, 1, 1))
# Region 8: the face keeps the colours VRoid gave it (see living.gdshader).
OWN = 8
REGION = dict(face=OWN, eyes=OWN, skin=SKIN, hair=HAIR, top=TOP, legs=LEGS, shoes=SHOES)
# Share of each level's triangles.
SHARE = dict(face=.20, hair=.30, top=.11, legs=.08, skin=.15, shoes=.04, eyes=.02)
# Layers painted over the face and the eyes, then thrown away as geometry.
PAINTED = ("FaceBrow", "FaceEyelash", "FaceEyeline", "EyeIris", "EyeHighlight")
BONE_OF = dict(hips="hips", spine="spine", chest="chest", upperChest="chest", neck="chest", head="head",
               leftShoulder="chest", rightShoulder="chest", leftUpperArm="armL", leftLowerArm="foreL", leftHand="handL",
               rightUpperArm="armR", rightLowerArm="foreR", rightHand="handR", leftUpperLeg="thighL", leftLowerLeg="shinL",
               leftFoot="footL", leftToes="footL", rightUpperLeg="thighR", rightLowerLeg="shinR", rightFoot="footR", rightToes="footR")

def linear(c):
    return np.where(c <= .04045, c / 12.92, ((np.maximum(c, 0) + .055) / 1.055) ** 2.4)

def luma(rgb):
    return rgb @ np.array([.2126, .7152, .0722], dtype=np.float32)

def game(a):
    """Blender (z up, front +y) to the game (y up, front +z, left +x)."""
    return np.stack([-a[:, 0], a[:, 2], a[:, 1]], 1)

def kind_of(material):
    if "HAIR" in material and "Brow" not in material:
        return "hair"
    for key, kind in (("Face_00_SKIN", "face"), ("EyeWhite", "eyes"), ("Body_00_SKIN", "skin"), ("Shoes", "shoes"),
                      ("Bottoms", "legs"), ("Onepiece", "top"), ("Tops", "top"), ("Accessory", "top")):
        if key in material:
            return kind
    return next((key for key in PAINTED if key in material), None)

def gltf_json(path):
    with open(path, "rb") as f:
        f.read(12)
        length, _ = struct.unpack("<II", f.read(8))
        return json.loads(f.read(length))

def load(path):
    """The posed-ready armature, its meshes, and which model node is each humanoid bone."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    link = os.path.join(bpy.app.tempdir, "model.glb")
    os.symlink(os.path.abspath(path), link)
    bpy.ops.import_scene.gltf(filepath=link)
    doc = gltf_json(path)
    vrm = doc["extensions"]["VRM"]
    human = {b["bone"]: doc["nodes"][b["node"]]["name"] for b in vrm["humanoid"]["humanBones"]}
    factors = {m["name"]: np.array(m.get("vectorProperties", {}).get("_Color", [1, 1, 1, 1])[:3], dtype=np.float32) for m in vrm["materialProperties"]}
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.data.materials]
    return arm, meshes, human, factors

def turn_bone(arm, name, child, target):
    """Turns a pose bone so that the line to its child points along target (armature space)."""
    bpy.context.view_layer.update()
    bone, end = arm.pose.bones[name], arm.pose.bones[child]
    now = (end.head - bone.head).normalized()
    pivot = bone.head.copy()
    q = now.rotation_difference(target.normalized())
    bone.matrix = Matrix.Translation(pivot) @ q.to_matrix().to_4x4() @ Matrix.Translation(-pivot) @ bone.matrix

def pose(arm, human, seated=False):
    """From the T pose to the rest pose of the cast: arms 35 degrees from the body."""
    back = arm.matrix_world.to_3x3().inverted()
    for side, sign in (("left", 1), ("right", -1)):
        # In the game the left is +x, which is -x in Blender.
        upper = Vector((-sign * math.sin(.62), .03, -math.cos(.62)))
        lower = Vector((-sign * math.sin(.62), .12, -math.cos(.62)))
        turn_bone(arm, human[side + "UpperArm"], human[side + "LowerArm"], back @ upper)
        turn_bone(arm, human[side + "LowerArm"], human[side + "Hand"], back @ lower)
        if seated:
            turn_bone(arm, human[side + "UpperLeg"], human[side + "LowerLeg"], back @ Vector((-sign * .05, 1, -.02)))
            turn_bone(arm, human[side + "LowerLeg"], human[side + "Foot"], back @ Vector((0, .12, -1)))
    bpy.context.view_layer.update()

def bone_table(arm, human):
    """Each bone of the model belongs to the nearest humanoid bone above it."""
    direct = {human[k]: v for k, v in BONE_OF.items() if k in human}
    table = {}
    for bone in arm.data.bones:
        cur = bone
        while cur and cur.name not in direct:
            cur = cur.parent
        table[bone.name] = direct[cur.name] if cur else "hips"
    return table

class Part:
    """Triangles of one kind: corners in game space, with normals, uvs, weights and picture."""
    def __init__(s):
        s.p, s.n, s.uv, s.ids, s.w, s.tex, s.group = [], [], [], [], [], [], []

    def close(s):
        for key in ("p", "n", "uv", "ids", "w", "tex", "group"):
            setattr(s, key, np.concatenate(getattr(s, key)))
        return s

def image_pixels(mat, factors, images, index):
    node = next(n for n in mat.node_tree.nodes if n.type == "TEX_IMAGE" and n.image)
    factor = factors.get(mat.name.split(".00")[0], np.ones(3, dtype=np.float32))
    key = (node.image.name, *factor.round(3).tolist())
    if key not in index:
        w, h = node.image.size
        px = np.empty(w * h * 4, dtype=np.float32)
        node.image.pixels.foreach_get(px)
        px = px.reshape(h, w, 4)
        px[..., :3] *= factor
        index[key] = len(images)
        images.append(px)
    return index[key]

def read(arm, meshes, human, factors):
    """Every surface of the posed model, sorted by kind."""
    table = bone_table(arm, human)
    graph = bpy.context.evaluated_depsgraph_get()
    parts, images, index, groups = {}, [], {}, 0
    for ob in meshes:
        posed = ob.evaluated_get(graph)
        me = posed.to_mesh()
        me.calc_loop_triangles()
        world = np.array(ob.matrix_world, dtype=np.float64)
        co = np.array([v.co for v in me.vertices], dtype=np.float64) @ world[:3, :3].T + world[:3, 3]
        no = np.array([v.normal for v in me.vertices], dtype=np.float64) @ np.linalg.inv(world[:3, :3])
        names = [table.get(g.name, "hips") for g in ob.vertex_groups]
        ids, wei = np.zeros((len(co), 2), dtype=np.uint8), np.ones(len(co), dtype=np.float32)
        for i, v in enumerate(ob.data.vertices):
            total = {}
            for g in v.groups:
                if g.weight > 1e-4:
                    total[names[g.group]] = total.get(names[g.group], 0) + g.weight
            top = sorted(total.items(), key=lambda x: -x[1])[:2] or [("hips", 1)]
            ids[i] = BONES.index(top[0][0]), BONES.index(top[-1][0])
            wei[i] = top[0][1] / sum(t[1] for t in top) if len(top) > 1 else 1.0
        uvs = me.uv_layers.active.data
        for slot, mat in enumerate(me.materials):
            kind = kind_of(mat.name)
            tris = [t for t in me.loop_triangles if t.material_index == slot]
            if not kind or not tris:
                continue
            tex = image_pixels(mat, factors, images, index)
            verts = np.array([t.vertices for t in tris]).ravel()
            loops = np.array([t.loops for t in tris]).ravel()
            part = parts.setdefault(kind, Part())
            part.p.append(game(co[verts]).astype(np.float32))
            part.n.append(game(no[verts]).astype(np.float32))
            part.uv.append(np.array([uvs[i].uv for i in loops], dtype=np.float32))
            part.ids.append(ids[verts])
            part.w.append(wei[verts])
            part.tex.append(np.full(len(tris), tex))
            part.group.append(np.full(len(tris), groups))
            groups += 1
        posed.to_mesh_clear()
    return {k: v.close() for k, v in parts.items()}, images

class Surface:
    """Ray casting and colour lookup over one part."""
    def __init__(s, part, images):
        s.part, s.images = part, images
        s.tris = np.arange(len(part.p)).reshape(-1, 3)
        s.tree = BVHTree.FromPolygons(part.p.tolist(), s.tris.tolist())

    def texel(s, i, point):
        a, b, c = s.part.p[s.tris[i]]
        v0, v1, v2 = b - a, c - a, np.array(point) - a
        d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1
        den = d00 * d11 - d01 * d01
        v, w = ((d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den) if abs(den) > 1e-18 else (0, 0)
        uv = np.clip([1 - v - w, v, w], 0, 1) @ s.part.uv[s.tris[i]]
        image = s.images[s.part.tex[i]]
        h, width = image.shape[:2]
        return image[int((uv[1] % 1) * h) % h, int((uv[0] % 1) * width) % width]

def cells(part, kind):
    """Page uvs: each picture of the part keeps its own layout inside a cell of the tile."""
    x, y, w, h = [v / 4 for v in TILES[kind]]
    used = sorted(set(part.tex.tolist()))
    across = math.ceil(math.sqrt(len(used) * w / h))
    down = math.ceil(len(used) / across)
    cell = np.array([w / across, h / down])
    pad = 3 / SIZE
    out = np.empty((len(part.p), 2), dtype=np.float32)
    for k, tex in enumerate(used):
        take = np.repeat(part.tex == tex, 3)
        uv = part.uv[take]
        # Only the area of the picture that the triangles use.
        low, high = uv.min(0), uv.max(0)
        origin = np.array([x, y]) + cell * (k % across, k // across)
        out[take] = origin + pad + (uv - low) / np.maximum(high - low, 1e-6) * (cell - 2 * pad)
    return out

def paint(parts, images, paged):
    """The page: r light, g second colour, b accent, a warmth, as sculpt.py paints it."""
    page = np.zeros((SIZE, SIZE, 4), dtype=np.float32)
    page[..., 0] = .5
    painted = np.zeros((SIZE, SIZE), dtype=bool)
    front_layers = [Surface(parts[k], images) for k in ("face", "eyes", *PAINTED) if k in parts]
    names = [k for k in ("face", "eyes", *PAINTED) if k in parts]
    # The plain tone of the face: skin is kept as a ratio to it, to take the look's tone.
    skin = front_layers[names.index("face")]
    sample = np.array([skin.texel(i, skin.part.p[skin.tris[i]].mean(0))[:3] for i in range(0, len(skin.tris), 3)])
    tone = linear(np.median(sample, 0))
    for kind, part in parts.items():
        if kind in PAINTED:
            continue
        corners = paged[kind].reshape(-1, 3, 2)
        who, bary = raster(np.arange(len(part.p)).reshape(-1, 3), corners, SIZE)
        ys, xs = np.nonzero(who >= 0)
        tri, b = who[ys, xs], bary[ys, xs]
        at = np.einsum("nk,nkj->nj", b, part.p.reshape(-1, 3, 3)[tri])
        uv = np.einsum("nk,nkj->nj", b, part.uv.reshape(-1, 3, 2)[tri])
        rgba = np.empty((len(tri), 4), dtype=np.float32)
        for tex in set(part.tex[tri].tolist()):
            take = part.tex[tri] == tex
            image = images[tex]
            h, w = image.shape[:2]
            rgba[take] = image[((uv[take, 1] % 1) * h).astype(int) % h, ((uv[take, 0] % 1) * w).astype(int) % w]
        rgb = linear(rgba[:, :3])
        ink = np.zeros((len(tri), 4), dtype=np.float32)
        if kind in ("face", "eyes"):
            front = float(max(s.part.p[:, 2].max() for s in front_layers)) + .05
            down = Vector((0, 0, -1))
            normal = np.einsum("nk,nkj->nj", b, part.n.reshape(-1, 3, 3)[tri])
            normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
            for i, p in enumerate(at):
                colour, share = rgb[i].copy(), 1.0 if kind == "face" else 0.0
                if normal[i][2] > .15 or kind == "eyes":
                    hits = []
                    for name, surface in zip(names, front_layers):
                        if name in ("face", "eyes"):
                            continue
                        hit, _, t, dist = surface.tree.ray_cast(Vector((float(p[0]), float(p[1]), front)), down)
                        if hit is not None and hit.z > p[2] - .03:
                            hits.append((dist, name, surface.texel(t, hit)))
                    # The layers as VRoid drew them, from the back to the front.
                    for _, name, texel in sorted(hits, key=lambda h: -h[0]):
                        alpha = float(texel[3])
                        colour = colour + (linear(texel[:3]) - colour) * alpha
                        share *= 1 - alpha
                if share > .6:
                    ink[i] = (*np.clip(colour / tone * .5, 0, 1), 1)
                else:
                    ink[i] = (*np.sqrt(np.clip(colour, 0, 1)), 0)
        else:
            if kind == "skin":
                mid = float(luma(tone))
            else:
                mid = max(float(np.median(luma(rgb))), 1e-3)
            # Hair and cloth take the colour of the look; only their painted light and seams stay.
            ink[:, 0] = np.clip(luma(rgb) / mid, .35, 1.6) * .5
        page[ys, xs] = ink
        painted[ys, xs] = True
    return spread_edges(page, painted)

def spread_edges(page, painted):
    """Carries each island's paint outwards, so that no seam samples the empty page."""
    for _ in range(4):
        for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            take = np.roll(painted, step, axis) & ~painted
            page[take] = np.roll(page, step, axis)[take]
            painted |= take
    return page

def shade(page, region, look):
    """preview.tint, plus the region that keeps its own colours."""
    own = region == OWN
    rgb = tint(page, np.where(own, SKIN, region), look)
    skin = page[..., :3] * look[SKIN][0] * 2
    face = np.where(page[..., 3:] > .5, skin, page[..., :3] ** 2)
    return np.clip(np.where(own[..., None], face, rgb), 0, 1)

def uncovered(parts, uv):
    """Drops the skin that the clothes hide, so that its triangles go to what shows."""
    cloth = [Surface(parts[k], None) for k in ("top", "legs", "shoes") if k in parts]
    skin = parts["skin"]
    corners = skin.p.reshape(-1, 3, 3)
    seen, keep = {}, np.ones(len(corners), dtype=bool)
    for i, tri in enumerate(corners):
        hidden = 0
        for k in range(3):
            key = tuple(np.round(tri[k] * 1e4).astype(int))
            if key not in seen:
                n = skin.n[i * 3 + k]
                start = (tri[k] - n * .006).tolist()
                seen[key] = any(c.tree.ray_cast(Vector(start), Vector(n.tolist()), .06)[0] is not None for c in cloth)
            hidden += seen[key]
        keep[i] = hidden < 3
    spread = np.repeat(keep, 3)
    for key in ("p", "n", "uv", "ids", "w"):
        setattr(skin, key, getattr(skin, key)[spread])
    skin.tex, skin.group = skin.tex[keep], skin.group[keep]
    return uv[spread]

def reduce(part, uv, budget, solid=False, clear=None):
    """Welds the corners, then collapses edges until the part fits its budget."""
    # Welded by place alone: left apart at the seams of the picture, the collapse would open cracks.
    key = np.round(part.p * 2e4).astype(np.int64)
    _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
    faces = back.ravel().reshape(-1, 3)
    loops = np.arange(len(faces) * 3).reshape(-1, 3)
    if solid and clear:
        # Nothing of the melted shell may hang over the eyes: take those locks out.
        mid = part.p.reshape(-1, 3, 3).mean(1)
        over = (mid[:, 2] > clear[1]) & (mid[:, 1] < clear[0]) & (np.abs(mid[:, 0]) < .075)
        faces, loops = faces[~over], loops[~over]
    whole = (faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])
    faces, loops = faces[whole], loops[whole]
    me = bpy.data.meshes.new("part")
    me.from_pydata(part.p[first].tolist(), [], faces.tolist())
    layer = me.uv_layers.new()
    layer.data.foreach_set("uv", uv[loops.ravel()].astype(np.float32).ravel())
    ob = bpy.data.objects.new("part", me)
    bpy.context.collection.objects.link(ob)
    count = len(faces)
    if solid:
        # From afar, separate locks thinned one by one leave the head bald: melt them
        # into one closed shape first.
        shell = ob.modifiers.new("s", "SOLIDIFY")
        shell.thickness, shell.offset = .007, 0
        melt = ob.modifiers.new("r", "REMESH")
        melt.mode, melt.voxel_size, melt.use_remove_disconnected = "VOXEL", .009, False
        graph = bpy.context.evaluated_depsgraph_get()
        temp = ob.evaluated_get(graph).to_mesh()
        temp.calc_loop_triangles()
        count = len(temp.loop_triangles)
        ob.evaluated_get(graph).to_mesh_clear()
    if count > budget:
        mod = ob.modifiers.new("d", "DECIMATE")
        mod.ratio = budget / count
        mod.use_collapse_triangulate = True
    graph = bpy.context.evaluated_depsgraph_get()
    done = ob.evaluated_get(graph).to_mesh()
    done.calc_loop_triangles()
    co = np.array([v.co for v in done.vertices], dtype=np.float32)
    data = None if solid else done.uv_layers.active.data
    seen, out_p, out_uv, tris = {}, [], [], []
    for t in done.loop_triangles:
        row = []
        for vertex, loop in zip(t.vertices, t.loops):
            u = tuple(data[loop].uv) if data else (0.0, 0.0)
            k = (vertex, round(u[0] * 4096), round(u[1] * 4096))
            if k not in seen:
                seen[k] = len(out_p)
                out_p.append(co[vertex])
                out_uv.append(u)
            row.append(seen[k])
        tris.append(row)
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    p = np.array(out_p, dtype=np.float32)
    # Normals, weights and nothing else come from the nearest point of the full model.
    source = Surface(part, None)
    n = np.empty_like(p)
    ids, w = np.empty((len(p), 2), dtype=np.uint8), np.empty(len(p), dtype=np.float32)
    out_uv = np.array(out_uv, dtype=np.float32)
    for i, x in enumerate(p):
        hit, _, t, _ = source.tree.find_nearest(x.tolist())
        corner = source.tris[t]
        near = corner[np.argmin(np.linalg.norm(part.p[corner] - x, axis=1))]
        n[i], ids[i], w[i] = part.n[near], part.ids[near], part.w[near]
        if solid:
            out_uv[i] = uv[near]
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    return p, n, np.array(out_uv, dtype=np.float32), np.array(tris, dtype=np.int32), ids, w

def shape_body(role, parts, joints):
    """Makes this VRoid body stouter or thinner, and gives children their bigger heads."""
    trunk = [BONES.index(b) for b in ("hips", "spine", "chest")]
    arms = [BONES.index(b) for b in ("armL", "foreL", "handL", "armR", "foreR", "handR")]
    g, big = GIRTH.get(role, 1.0), HEAD.get(role, 1.0)
    axis = joints["hips"][[0, 2]].copy()
    push = (g - 1) * abs(joints["armL"][0] - axis[0]) * .8
    neck = joints["head"].copy()
    for part in parts.values():
        ids = part.ids
        for bones, apply in ((trunk, "trunk"), (arms, "arm")):
            share = np.where(np.isin(ids[:, 0], bones), part.w, 0) + np.where(np.isin(ids[:, 1], bones), 1 - part.w, 0)
            if apply == "trunk":
                part.p[:, [0, 2]] += ((part.p[:, [0, 2]] - axis) * (g - 1) * share[:, None]).astype(np.float32)
            else:
                part.p[:, 0] += (np.sign(part.p[:, 0] - axis[0]) * push * share).astype(np.float32)
        head = np.where(ids[:, 0] == BONES.index("head"), part.w, 0) + np.where(ids[:, 1] == BONES.index("head"), 1 - part.w, 0)
        part.p += ((part.p - neck) * (big - 1) * head[:, None]).astype(np.float32)
    for name in joints:
        if name.startswith(("arm", "fore", "hand")) or name == "prop":
            joints[name][0] += np.sign(joints[name][0] - axis[0]) * push

def head_box(points):
    """Middle and width of a head, from the chin up."""
    low, high = points.min(0), points.max(0)
    return (low + high) / 2, float(high[0] - low[0])

def dress(role, figure, pieces, parts, joints, scale):
    """What this role wears and carries, built as for the old cast and moved onto the new body."""
    worn = [p for p in pieces if p.name in ACCESSORIES]
    if not worn:
        return None
    levels, page, _ = assemble(worn, figure.J, BONES, SIZE // 4)
    head = np.concatenate([surface(p.shape, (-1.1, -.05, -.9), (1.1, 2.2, 1.2), .012)[0] for p in pieces if p.name in ("head", "hair")])
    old_mid, old_wide = head_box(head[head[:, 1] > figure.J["head"][1]])
    mine = np.concatenate([parts[k].p for k in ("face", "hair") if k in parts])
    new_mid, new_wide = head_box(mine[mine[:, 1] > joints["head"][1]])
    on_head = {BONES.index("head")}
    old_names = {p.name for p in worn}
    ratio = new_wide / old_wide
    if "helmet" in old_names:
        shell = surface(next(p for p in worn if p.name == "helmet").shape, (-1.1, -.05, -.9), (1.1, 2.2, 1.2), .008)[0]
        ratio = max(1.0, ratio)
        # The window of the visor is .6 of a head below the top of the shell.
        window = old_mid[1] + (shell[:, 1].max() - .6 * np.ptp(shell[:, 0]) / .94 - old_mid[1]) * ratio
        lift_helmet = parts["eyes"].p[:, 1].mean() - window
        # And the face has to sit at the window, not deep inside.
        nose = old_mid[2] + (head[:, 2].max() - old_mid[2]) * ratio
        push_helmet = parts["face"].p[:, 2].max() - new_mid[2] - nose + old_mid[2]
    lift, glasses_top = np.zeros(3, dtype=np.float32), 0.0
    if "glasses" in old_names:
        lenses = surface(next(p for p in worn if p.name == "glasses").shape, (-1.1, -.05, -.9), (1.1, 2.2, 1.2), .008)[0]
        seen = new_mid + (np.array([0, np.median(lenses[:, 1]), lenses[:, 2].max()]) - old_mid) * ratio
        eyes = parts["eyes"].p
        glasses_top = float(lenses[:, 1].max()) + .004
        lift = np.array([0, eyes[:, 1].mean() - seen[1], eyes[:, 2].max() + .022 - seen[2]], dtype=np.float32)
    for level in levels:
        p = level["p"].copy()
        for i, (main, other) in enumerate(level["ids"]):
            bone = BONES[main]
            if main in on_head and old_names & set(ON_HEAD):
                p[i] = new_mid + (level["p"][i] - old_mid) * ratio
                if "helmet" in old_names:
                    p[i][1] += lift_helmet
                    p[i][2] += push_helmet
                # Only the glasses reach down to the face; hats stay where they are.
                if "glasses" in old_names and level["p"][i][1] < glasses_top:
                    p[i] += lift
                continue
            # Everything else follows the joint it hangs from.
            anchor = "hips" if bone.startswith("wheel") else "handR" if bone == "prop" else bone
            where = np.array(figure.J.get(anchor, figure.J["hips"]), dtype=np.float32)
            p[i] = joints[anchor] + (level["p"][i] - where) * scale
        # A hat sits down on the hair of this head, whatever room the old one had.
        sinks = next((depth for name, depth in HATS.items() if name in old_names), None)
        if sinks is not None:
            hat = np.array([BONES[main] in on_head for main, _ in level["ids"]])
            if "glasses" in old_names:
                hat &= level["p"][:, 1] >= glasses_top
            if hat.any():
                p[hat, 1] += np.percentile(mine[:, 1], 99.5) + sinks - p[hat, 1].max()
        level["p"] = p.astype(np.float32)
        x, y = TILES["gear"][0] / 4, TILES["gear"][1] / 4
        level["uv"] = (level["uv"] * .25 + np.array([x, y])).astype(np.float32)
    for name in ("wheelL", "wheelR", "prop"):
        if name in figure.J:
            anchor = "handR" if name == "prop" else "hips"
            joints[name] = joints[anchor] + (np.array(figure.J[name]) - np.array(figure.J[anchor])) * scale
    return levels, page

def text_mask(text, out_w, out_h, bold_paths=("/System/Library/Fonts/Supplemental/Arial Bold.ttf", "/System/Library/Fonts/Supplemental/Arial Black.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf")):
    """Rasterizes bold sans-serif text into an anti-aliased float32 mask (out_h, out_w) in [0, 1], row 0 = bottom."""
    curve = bpy.data.curves.new("u_txt", "FONT")
    curve.body = text
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.resolution_u = 6
    curve.space_character = 0.96
    for fp in bold_paths:
        if os.path.exists(fp):
            curve.font = bpy.data.fonts.load(fp, check_existing=True)
            break
    ob = bpy.data.objects.new("u_txt", curve)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    me = ob.evaluated_get(dg).to_mesh()
    me.calc_loop_triangles()
    pts = np.array([v.co[:2] for v in me.vertices], dtype=np.float32)
    tris = np.array([t.vertices for t in me.loop_triangles], dtype=np.int32)
    ob.evaluated_get(dg).to_mesh_clear()
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.curves.remove(curve)
    lo, hi = pts.min(0), pts.max(0)
    span = np.maximum(hi - lo, 1e-6)
    # Fill the target box cleanly (sporty condensed sans-serif look like the uniform).
    ss = 4
    sw, sh = out_w * ss, out_h * ss
    sx = (sw - 2 * ss) / span[0]
    sy = (sh - 2 * ss) / span[1]
    uv = pts - (lo + hi) * 0.5
    uv[:, 0] = (uv[:, 0] * sx + sw * 0.5) / sw
    uv[:, 1] = (uv[:, 1] * sy + sh * 0.5) / sh
    # Rasterize onto square buffer max(sw, sh) so sculpt.raster works directly.
    sq = max(sw, sh)
    uv_sq = np.stack([uv[:, 0] * (sw / sq), uv[:, 1] * (sh / sq)], 1).astype(np.float32)
    who, _ = raster(tris, uv_sq[tris], sq)
    hit = (who[:sh, :sw] >= 0).astype(np.float32)
    return hit.reshape(out_h, ss, out_w, ss).mean((1, 3))

def paint_school_uniform(page, parts, paged, role):
    """Paints the Sao Paulo municipal school uniform on boy and girl:
    white raglan tee with navy crew collar, 'SP' on left chest, 'PREFEITURA' on back;
    navy shorts with royal blue double side stripes down both outer seams."""
    top = parts["top"]
    top_corners = paged["top"].reshape(-1, 3, 2)
    who, bary = raster(np.arange(len(top.p)).reshape(-1, 3), top_corners, SIZE)
    ys, xs = np.nonzero(who >= 0)
    tri, b = who[ys, xs], bary[ys, xs]
    at = np.einsum("nk,nkj->nj", b, top.p.reshape(-1, 3, 3)[tri])
    no = np.einsum("nk,nkj->nj", b, top.n.reshape(-1, 3, 3)[tri])
    # Clean crisp white shirt body (removes dark VRoid hem line while keeping soft folds).
    lum = np.clip(page[ys, xs, 0], .47, .53)
    navy = np.zeros(len(ys), dtype=np.float32)
    seam_accent = np.zeros(len(ys), dtype=np.float32)
    # Shirt torso extents from the actual mesh.
    mid_mask = (np.abs(at[:, 0]) < .095) & (at[:, 1] > .55)
    y_top = float(np.percentile(at[mid_mask, 1], 99.5))
    y_hem = float(np.percentile(at[mid_mask, 1], 1.0))
    span_y = max(.25, y_top - y_hem)
    front_m = (no[:, 2] > .30) & (at[:, 1] > y_hem + .04)
    back_m = (no[:, 2] < -.30) & (at[:, 1] > y_hem + .04)
    # Smooth curved navy crew-neck collar ring (no jagged UV edge artifacts).
    f_neck = front_m & (np.abs(at[:, 0]) < .025)
    b_neck = back_m & (np.abs(at[:, 0]) < .025)
    y_nf = float(at[f_neck, 1].max()) if f_neck.any() else y_top - .02
    y_nb = float(at[b_neck, 1].max()) if b_neck.any() else y_top
    f_side = front_m & (np.abs(np.abs(at[:, 0]) - .048) < .012)
    b_side = back_m & (np.abs(np.abs(at[:, 0]) - .048) < .012)
    y_sf = float(at[f_side, 1].max()) if f_side.any() else y_top
    y_sb = float(at[b_side, 1].max()) if b_side.any() else y_top
    # Elliptical rib band hugging the neck opening on front, back and shoulder edge.
    def crew_collar(mask, y_center, y_shoulder, rx, ry, band):
        if not mask.any():
            return np.zeros(len(ys), dtype=np.float32)
        cy_e = max(y_shoulder + .004, y_center + ry * .92)
        d_norm = np.hypot(at[:, 0] / rx, (at[:, 1] - cy_e) / ry)
        edge_inner = 1.0
        edge_outer = 1.0 + band / max(rx, ry) * 1.15
        # Soft anti-aliased edge for crisp ribbed crew neck.
        on_band = mask & (at[:, 1] >= y_center - band * 1.45) & (np.abs(at[:, 0]) <= rx + band * 1.3) & (d_norm <= edge_outer)
        # Also include the very top collar rim pixels around the neck hole.
        rim = mask & (np.abs(at[:, 0]) <= rx * 1.08) & (at[:, 1] >= y_shoulder - band * .85) & (d_norm >= .72) & (d_norm <= edge_outer)
        return np.where(on_band | rim, 1.0, 0.0).astype(np.float32)
    navy = np.maximum(navy, crew_collar(no[:, 2] >= 0.0, y_nf, y_sf, rx=.052, ry=.036, band=.015))
    navy = np.maximum(navy, crew_collar(no[:, 2] < 0.0, y_nb, y_sb, rx=.052, ry=.022, band=.014))
    # Subtle raglan seams sloping from collar edges to armpits on front and back.
    for side_m, y_col in ((front_m, y_sf), (back_m, y_sb)):
        t_y = np.clip((y_col - at[:, 1]) / (span_y * .32), 0.0, 1.0)
        x_line = .056 + t_y * .048
        on_raglan = side_m & (at[:, 1] <= y_col + .004) & (at[:, 1] >= y_col - span_y * .30) & (np.abs(np.abs(at[:, 0]) - x_line) < .0022)
        seam_accent = np.maximum(seam_accent, on_raglan.astype(np.float32) * .65)
    # Stamp crisp 3D-projected text on front and back torso.
    def stamp(mask, text, cx, cy, half_w, half_h, flip_x=False):
        if not mask.any():
            return
        w_px = max(32, int(round(half_w * 2 * 1000)))
        h_px = max(24, int(round(half_h * 2 * 1000)))
        bm = text_mask(text, w_px, h_px)
        dx = at[mask, 0] - cx
        if flip_x:
            dx = -dx
        dy = at[mask, 1] - cy
        inside = (np.abs(dx) <= half_w) & (np.abs(dy) <= half_h)
        if not inside.any():
            return
        u = np.clip(((dx[inside] + half_w) / (2 * half_w) * (w_px - 1)).round().astype(int), 0, w_px - 1)
        v = np.clip(((dy[inside] + half_h) / (2 * half_h) * (h_px - 1)).round().astype(int), 0, h_px - 1)
        idx = np.nonzero(mask)[0][inside]
        navy[idx] = np.maximum(navy[idx], bm[v, u])
    # Front "SP": wearer's left chest (+x, viewer's right when looking at front).
    stamp(front_m, "SP", cx=.052, cy=y_hem + span_y * .69, half_w=.026, half_h=.021, flip_x=False)
    # Back "PREFEITURA": centered across upper-mid back (clear of girl's hair and sleeves).
    back_cy = y_hem + span_y * (.57 if role == "girl" else .68)
    back_hw = .076 if role == "girl" else .086
    stamp(back_m, "PREFEITURA", cx=0.0, cy=back_cy, half_w=back_hw, half_h=.023, flip_x=True)
    # Write shirt channels: r = crisp white shading, g = navy, b = raglan seam.
    # For pixels covered by navy (collar/text), use neutral luminance .5 so navy keeps true color.
    out_lum = lum * (1.0 - navy) + .50 * navy
    page[ys, xs, 0] = out_lum
    page[ys, xs, 1] = navy
    page[ys, xs, 2] = seam_accent * (1.0 - navy)
    page[ys, xs, 3] = 0.0
    # --- Shorts (region "legs"): dark navy with bright royal blue double outer side stripes ---
    if "legs" in parts:
        legs = parts["legs"]
        leg_corners = paged["legs"].reshape(-1, 3, 2)
        wl, bl = raster(np.arange(len(legs.p)).reshape(-1, 3), leg_corners, SIZE)
        yl, xl = np.nonzero(wl >= 0)
        tl, br = wl[yl, xl], bl[yl, xl]
        atl = np.einsum("nk,nkj->nj", br, legs.p.reshape(-1, 3, 3)[tl])
        # Outer seam of both legs along center z ~ 0 (smooth continuous line with no normal seam zigzag).
        outer = np.abs(atl[:, 0]) > .072
        az = np.abs(atl[:, 2])
        stripe = outer & ((az >= .0038) & (az <= .0140))
        # Crisp navy shading + bright royal blue double stripes.
        ll = np.clip(page[yl, xl, 0], .45, .54)
        sm = stripe.astype(np.float32)
        page[yl, xl, 0] = ll * (1.0 - sm) + .50 * sm
        page[yl, xl, 1] = sm
        page[yl, xl, 2] = 0.0
        page[yl, xl, 3] = 0.0
    # Keep edge pixels cleanly padded around top & legs UV islands.
    used = np.zeros((SIZE, SIZE), dtype=bool)
    used[ys, xs] = True
    if "legs" in parts:
        used[yl, xl] = True
    for _ in range(3):
        for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            take = np.roll(used, step, axis) & ~used
            # Only bleed inside the top/legs tiles (rows 512..768).
            band = np.zeros_like(take)
            band[512:768, :] = True
            take &= band
            page[take] = np.roll(page, step, axis)[take]
            used |= take
    return page

def build(role, path, out):
    from cast import CAST
    from motion import HEIGHT
    figure, outfit, looks = CAST[role]()
    if role in modular.MIXES:
        arm, meshes, human, factors = modular.compose(role, path)
        factors = {k: np.array(v, dtype=np.float32) for k, v in factors.items()}
    else:
        arm, meshes, human, factors = load(path)
    pose(arm, human, role == "wheels")
    parts, images = read(arm, meshes, human, factors)
    joints = {}
    for humanoid, bone in BONE_OF.items():
        if bone not in joints and humanoid in human and humanoid not in ("upperChest", "neck", "leftShoulder", "rightShoulder", "leftToes", "rightToes"):
            head = game(np.array([arm.matrix_world @ arm.pose.bones[human[humanoid]].head]))[0]
            joints[bone] = head.astype(np.float64)
    joints["prop"] = joints["handR"].copy()
    joints["wheelL"], joints["wheelR"] = np.zeros(3), np.zeros(3)
    shape_body(role, parts, joints)
    if any(p.name == "helmet" for p in outfit):
        parts.pop("hair", None)
    low = min(part.p[:, 1].min() for part in parts.values())
    high = max(part.p[:, 1].max() for part in parts.values())
    # A seated person keeps the seat where the chair of the old cast has it.
    scale = (figure.J["head"][1] - figure.J["hips"][1]) / (joints["head"][1] - joints["hips"][1]) if role == "wheels" else HEIGHT[role] / (high - low)
    origin = np.array([joints["hips"][0], low, joints["hips"][2]])
    if role == "wheels":
        origin = joints["hips"] - np.array(figure.J["hips"]) / scale
    for part in parts.values():
        part.p = ((part.p - origin) * scale).astype(np.float32)
    for name in joints:
        if not name.startswith("wheel"):
            joints[name] = (joints[name] - origin) * scale
    # As in an anime, the face takes the light almost as one surface: no hard shadow
    # beside the nose or under the mouth.
    for kind in ("face", "eyes"):
        n = parts[kind].n
        flat = n * .2 + np.array([0, .25, .8], dtype=np.float32)
        parts[kind].n = np.where(n[:, 2:] > 0, flat / np.linalg.norm(flat, axis=1, keepdims=True), n).astype(np.float32)
    paged = {kind: cells(part, kind) for kind, part in parts.items() if kind not in PAINTED}
    page = paint(parts, images, paged)
    if role in ("boy", "girl"):
        page = paint_school_uniform(page, parts, paged, role)
    if "skin" in parts:
        paged["skin"] = uncovered(parts, paged["skin"])
    # Skin moves in and cloth out a little, so that the body does not show through
    # the clothes after the triangles are thinned or a joint bends.
    for kind, gap in (("skin", -.007), ("top", .008), ("legs", .002)):
        if kind in parts:
            hands = [BONES.index("handL"), BONES.index("handR")]
            take = ~np.isin(parts[kind].ids[:, 0], hands)
            # One direction for the corners that share a place: by their own normals
            # the two sides of a seam part ways, and the background shows through.
            back = np.unique(np.round(parts[kind].p * 2e4).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
            out_way = np.zeros((back.max() + 1, 3))
            np.add.at(out_way, back, parts[kind].n)
            out_way /= np.maximum(np.linalg.norm(out_way, axis=1, keepdims=True), 1e-9)
            # Children's shorts reach up under the shirt: it stands farther out.
            if kind == "top" and role in ("boy", "girl"):
                gap = .014
            parts[kind].p[take] += (out_way[back][take] * gap).astype(np.float32)
    eyes = parts["eyes"].p
    # The height of the brows and how far forward the forehead is.
    brow = (float(eyes[:, 1].max()) + .016, float(eyes[:, 2].max()) - .035)
    levels = []
    for budget in BUDGET:
        pieces = [(kind, reduce(parts[kind], paged[kind], FACE[kind][len(levels)] if kind in FACE else max(90 if kind in ("skin", "hair") else 40, int(budget * SHARE[kind])), kind == "hair" and len(levels) > 0, brow)) for kind in paged]
        base, tris = 0, []
        for _, piece in pieces:
            tris.append(piece[3] + base)
            base += len(piece[0])
        level = {key: np.concatenate([piece[i] for _, piece in pieces]) for i, key in ((0, "p"), (1, "n"), (2, "uv"), (4, "ids"), (5, "w"))}
        # Godot's front faces run clockwise, the other way round from Blender's.
        level["t"] = np.concatenate(tris)[:, ::-1].copy()
        level["region"] = np.concatenate([np.full(len(piece[0]), REGION[kind], dtype=np.uint8) for kind, piece in pieces])
        levels.append(level)
    extra = dress(role, figure, outfit, parts, joints, max(.75, min(1.1, HEIGHT[role] / 1.74)))
    if extra:
        x, y, w, h = [v * SIZE // 4 for v in TILES["gear"]]
        page[y:y + h, x:x + w] = extra[1]
        for level, worn in zip(levels, extra[0]):
            base = len(level["p"])
            for key in ("p", "n", "uv", "ids", "w", "region"):
                level[key] = np.concatenate([level[key], worn[key].astype(level[key].dtype)])
            level["t"] = np.concatenate([level["t"], worn["t"].astype(level["t"].dtype) + base])
    if role in ("police", "policewoman"):
        import police_gear
        police_gear.apply(levels, page, parts, paged, joints)
    if role != "wheels":
        import props
        props.add(levels, page, BONES, max(.8, levels[0]["p"][:, 1].max() / 1.78))
    colours = np.array([[[hexa(c) for c in region] for region in look] for look in looks], dtype=np.float32)
    os.makedirs(out, exist_ok=True)
    with open(f"{out}/{role}.pickle", "wb") as f:
        pickle.dump(dict(name=role, levels=levels, page=page, looks=colours, raw=looks, joints=joints, bones=BONES), f)
    print(role, "tris", [len(l["t"]) for l in levels], "verts", [len(l["p"]) for l in levels])
    top = levels[0]
    t = top["t"][:, ::-1]
    who, _ = raster(t, top["uv"][t], SIZE)
    region = np.zeros((SIZE, SIZE), dtype=int)
    region[who >= 0] = top["region"][t[who[who >= 0]][:, 0]]
    h = top["p"][:, 1].max()
    views = [(level, shade(page, region, colours[0])) for level in levels]
    show(views, f"{out}/{role}.png", size=(1500, 640), turnings=(0,), spacing=h * .75, distance=h * 4.6, target=(0, h * .5, 0), angle=10, lift=.1, lens=62)
    head = joints["head"]
    show([(top, shade(page, region, colours[0]))], f"{out}/{role}_face.png", size=(480, 480), target=(0, head[1] + .09 * h / 1.7, 0), distance=1.0, angle=18, lift=.05)

if __name__ == "__main__":
    build(*sys.argv[sys.argv.index("--") + 1:][:3])
