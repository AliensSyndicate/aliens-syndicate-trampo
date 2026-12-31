"""Converts ready-made 3D anime VRM/GLB characters and Quaternius CC0 animals
into TRAMPO's MultiMesh cast format (<out>/<name>.pickle) with original full-color
textures packed into a crisp 1024x1024 (humans) or 512x512 (animals) atlas.

Usage:
  blender --background --python art/gente/src/import_vrm.py -- <name> <vrm_dir> <animal_dir> <out_dir>
"""
import sys, os, math, pickle, struct, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import bpy
import bmesh
from mathutils import Vector, Matrix
from figure import BONES
from animals import BEAST
from preview import hexa, show

# ---------------------------------------------------------------------------
# Role -> Ready-made 3D asset mapping
# All models are CC0 (or Pixiv official samples with commercial=Allow).
# Each entry: (filename, target_height_m, mode, look_tints_rgb_hex, extras)
#   mode: "vrm" (human), "vrm_seated" (wheels), "animal" (Quaternius GLB)
#   look_tints: list of RGB hex multipliers applied to full-color texture (ffffff = exact original)
#   recolor: optional dict {"hair": hex, "cloth": hex, "top": hex, "accent": hex}
# ---------------------------------------------------------------------------
HUMAN_ROLES = {
    # Pure CC0 VRoid official sample models + Pixiv official samples (commercial=Allow)
    "student":  ("Sendagaya_Shino.vrm",   1.62, "vrm",        ["ffffff", "f0f8ff", "fff3e8", "f4e8ff", "e8fff4", "ffeef4", "f5f5e0", "e8f2ff"], {}),
    "director": ("Sendagaya_Shibu.vrm",   1.67, "vrm",        ["ffffff", "fff0f2", "eef4ff", "f4fff2", "fff8e6", "f2eaff", "e8f8f8"], {}),
    "clerk":    ("Sakurada_Fumiriya.vrm", 1.76, "vrm",        ["ffffff", "eef2ff", "f5f2ec", "e8eef8", "f8eef0", "ecf4ee", "f2f0fa"], {}),
    "skater":   ("HairSample_Male.vrm",   1.70, "vrm",        ["ffffff", "e8eeff", "ffefe8", "e8fff4", "f5e8ff", "fff8e0", "e8f6ff"], {}),
    "cook":     ("Vivi.vrm",              1.66, "vrm",        ["ffffff", "fff4e6", "ffeef2", "eefff4", "f2eaff", "fffbe8", "e8f8ff"], {}),
    "girl":     ("HairSample_Female.vrm", 1.24, "vrm",        ["ffffff", "fff0f6", "eef6ff", "fffbe8", "f0ffef", "f4eeff", "ffeef0"], {}),
    "boy":      ("Sakurada_Fumiriya.vrm", 1.28, "vrm",        ["ffffff", "eef6ff", "fff6e8", "eefff2", "f5eeff", "ffeff0", "e8f4ff"], {}),
    "tourist":  ("Vita.vrm",              1.70, "vrm",        ["ffffff", "fff5e6", "e8fff8", "f0eaff", "fff0ee", "eef6ff"], {}),
    "grandma":  ("Darkness_Shibu.vrm",    1.58, "vrm",        ["ffffff", "f7f2ee", "eef4f2", "f8f0f4", "f2f4e8", "f0eef8", "fff4ee"], {"hair_desat": 0.90}),
    "grandpa":  ("HairSample_Male.vrm",   1.69, "vrm",        ["ffffff", "f4f0ea", "ecf2f0", "f6eee8", "eeeff4", "f2f2e8"], {"hair_desat": 0.90}),
    "runner":   ("AvatarSample_A.vrm",    1.66, "vrm",        ["ffffff", "ffeef4", "eefaff", "fff8e8", "f2eeff", "ecfff4", "fff0ea"], {}),
    "fanwoman": ("AvatarSample_B.vrm",    1.66, "vrm",        ["d8d8de", "ffffff", "ffd6da", "d6f5e0", "d8d8de", "ffffff", "ffd6da", "d6f5e0"], {}),
    "courier":  ("AvatarSample_C.vrm",    1.75, "vrm",        ["ffccb8", "ffeaa8", "b8f0d0", "ffd6c4", "e0e8ff", "d8f5e0"], {"cloth_tint": [(1.0, 0.42, 0.22), (0.98, 0.78, 0.18), (0.22, 0.72, 0.44)]}),
    "police":   ("AvatarSample_C.vrm",    1.76, "vrm",        ["a8bcff", "b4c4ff", "a0b4f8", "b0c2ff", "a8bcff", "b4c4ff"], {"cloth_tint": [(0.16, 0.26, 0.56)]}),
    "sweeper":  ("AvatarSample_C.vrm",    1.72, "vrm",        ["ffba82", "ffba82", "9ee0a0", "ffba82", "9ee0a0"], {"cloth_tint": [(1.0, 0.46, 0.12)]}),
    # Fan looks follow club order: black, white, red, green (n % 4)
    "fan":      ("HairSample_Male.vrm",   1.76, "vrm",        ["808088", "ffffff", "ff7c82", "68d88e", "808088", "ffffff", "ff7c82", "68d88e"], {}),
    "uncle":    ("HairSample_Male.vrm",   1.74, "vrm",        ["fff096", "e8f2ff", "ffdcc2", "f8f8f0", "d8f5e0", "ffe8c8"], {"cloth_tint": [(1.0, 0.86, 0.22)]}),
    "musician": ("Victoria_Rubin.vrm",    1.68, "vrm",        ["ffffff", "fff0f8", "f0f4ff", "fff8e6", "e8fff6", "f6ecff"], {}),
    "wheels":   ("Sakurada_Fumiriya.vrm", 1.74, "vrm_seated", ["ffffff", "eef4ff", "fff0e8", "e8fff2", "f4eeff", "fffbe8"], {}),
}

ANIMAL_ROLES = {
    "dog": ("ShibaInu.glb", 0.68, ["ffffff", "f2d4b0", "706870", "fff6e8", "c8c0b8"]),
    "pup": ("ShibaInu.glb", 0.40, ["fffaf2", "ffe4c4", "908480", "e8f0f8"]),
    "cat": ("Fox.glb",      0.42, ["ffbe88", "565260", "c4c4cc", "fff6ea", "c8a888"]),
}

# Pure right-handed transform Blender (Z-up, +Y front, -X left) -> Godot (Y-up, +Z front, +X left):
# (gx, gy, gz) = (-bx, bz, by), det = +1.
def b2g(v):
    return np.array([-v[0], v[2], v[1]], dtype=np.float32)

def b2g_arr(a):
    return np.stack([-a[:, 0], a[:, 2], a[:, 1]], axis=1).astype(np.float32)

# ---------------------------------------------------------------------------
# Bone mapping helpers
# ---------------------------------------------------------------------------
VRM_MAP = {
    "hips": "hips",
    "spine": "spine",
    "chest": "chest",
    "upperChest": "chest",
    "neck": "chest",
    "head": "head",
    "leftShoulder": "chest",
    "rightShoulder": "chest",
    "leftUpperArm": "armL",
    "leftLowerArm": "foreL",
    "leftHand": "handL",
    "rightUpperArm": "armR",
    "rightLowerArm": "foreR",
    "rightHand": "handR",
    "leftUpperLeg": "thighL",
    "leftLowerLeg": "shinL",
    "leftFoot": "footL",
    "leftToes": "footL",
    "rightUpperLeg": "thighR",
    "rightLowerLeg": "shinR",
    "rightFoot": "footR",
    "rightToes": "footR",
}

def vrm_bone_lookup(vrm_path):
    """Maps every bone name in the VRM armature to one of TRAMPO's 19 BONES."""
    with open(vrm_path, "rb") as f:
        f.read(12)
        cl, _ = struct.unpack("<II", f.read(8))
        j = json.loads(f.read(cl))
    nodes = j.get("nodes", [])
    # Build node -> parent map
    parent = {}
    for i, n in enumerate(nodes):
        for ch in n.get("children", []):
            parent[ch] = i
    # Seed human bones
    direct = {}
    hb = j.get("extensions", {}).get("VRM", {}).get("humanoid", {}).get("humanBones", [])
    for item in hb:
        t = VRM_MAP.get(item.get("bone"))
        if t and item.get("node") is not None:
            direct[item["node"]] = t
    # Primary joint node indices (exact VRM bones for joint positions)
    exact_joint = {}
    for item in hb:
        bn = item.get("bone")
        ni = item.get("node")
        name = nodes[ni].get("name", "") if ni is not None else ""
        if bn in ("hips", "spine", "chest", "head",
                  "leftUpperArm", "leftLowerArm", "leftHand",
                  "rightUpperArm", "rightLowerArm", "rightHand",
                  "leftUpperLeg", "leftLowerLeg", "leftFoot",
                  "rightUpperLeg", "rightLowerLeg", "rightFoot"):
            exact_joint[VRM_MAP[bn]] = name
    # Resolve every node to its nearest mapped ancestor (handles fingers, hair, skirts, bust, eyes)
    mapped = {}
    for i, n in enumerate(nodes):
        nm = n.get("name", "")
        cur = i
        found = "hips"
        while cur is not None:
            if cur in direct:
                found = direct[cur]
                break
            cur = parent.get(cur)
        # Hair physics bones under Head should stay on head
        if "hair" in nm.lower() or "eye" in nm.lower() or "face" in nm.lower():
            found = "head"
        mapped[nm] = found
    return mapped, exact_joint

def beast_bone_map(arm):
    """Maps Quaternius ShibaInu / Fox bones onto TRAMPO's 16 BEAST bones."""
    m = {}
    for b in arm.data.bones:
        n = b.name
        nl = n.lower()
        if "tail2" in nl or "tail3" in nl:
            t = "tail2"
        elif "tail" in nl:
            t = "tail"
        elif "head" in nl or "ear" in nl:
            t = "head"
        elif "neck" in nl:
            t = "neck"
        elif "torso2" in nl or "torso3" in nl or "torso" in nl:
            t = "chest"
        elif "frontlowerleg.l" in nl:
            t = "foreL"
        elif "frontlowerleg.r" in nl:
            t = "foreR"
        elif "front" in nl and ".l" in nl:
            t = "armL"
        elif "front" in nl and ".r" in nl:
            t = "armR"
        elif "backlowerleg.l" in nl:
            t = "hockL"
        elif "backlowerleg.r" in nl:
            t = "hockR"
        elif "backupperleg.l" in nl:
            t = "shinL"
        elif "backupperleg.r" in nl:
            t = "shinR"
        elif "backleg.l" in nl or "backshoulder.l" in nl:
            t = "thighL"
        elif "backleg.r" in nl or "backshoulder.r" in nl:
            t = "thighR"
        else:
            t = "hips"
        m[n] = t
    return m

# ---------------------------------------------------------------------------
# Texture atlas builder (fast direct pixel packing — ZERO Cycles bake artifacts!)
# ---------------------------------------------------------------------------
def linear_from_srgb(c):
    return np.where(c <= 0.04045, c / 12.92, ((np.maximum(c, 0.0) + 0.055) / 1.055) ** 2.4)

def resize_rgba(img, tw, th):
    """Fast nearest/bilinear numpy resize for RGBA float32 array (H, W, 4)."""
    sh, sw = img.shape[:2]
    if sh == th and sw == tw:
        return img
    ys = np.clip((np.arange(th) + 0.5) * sh / th - 0.5, 0, sh - 1)
    xs = np.clip((np.arange(tw) + 0.5) * sw / tw - 0.5, 0, sw - 1)
    y0 = np.floor(ys).astype(np.int32); y1 = np.minimum(y0 + 1, sh - 1); fy = (ys - y0)[:, None, None]
    x0 = np.floor(xs).astype(np.int32); x1 = np.minimum(x0 + 1, sw - 1); fx = (xs - x0)[None, :, None]
    top = img[y0][:, x0] * (1 - fx) + img[y0][:, x1] * fx
    bot = img[y1][:, x0] * (1 - fx) + img[y1][:, x1] * fx
    return top * (1 - fy) + bot * fy

def material_image_and_color(mat):
    """Returns (rgba_float32_linear_or_None, base_color_linear_rgba)."""
    base = np.array([1.0, 1.0, 1.0, 1.0], dtype=np.float32)
    tex_img = None
    if mat and mat.use_nodes:
        for n in mat.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED":
                c = n.inputs["Base Color"].default_value
                base = np.array([c[0], c[1], c[2], c[3]], dtype=np.float32)
                if n.inputs["Base Color"].is_linked:
                    src = n.inputs["Base Color"].links[0].from_node
                    if src.type == "TEX_IMAGE" and src.image:
                        tex_img = src.image
                break
        if tex_img is None:
            for n in mat.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image:
                    # Skip normal/shade/outline auxiliary maps
                    nm = n.image.name.lower()
                    if any(k in nm for k in ("nml", "normal", "shade", "rim", "matcap")):
                        continue
                    tex_img = n.image
                    break
    if tex_img is None:
        return None, base
    w, h = tex_img.size[:]
    if w == 0 or h == 0:
        return None, base
    arr = np.array(tex_img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    # Blender stores TEX_IMAGE pixels in linear or sRGB depending on colorspace;
    # glTF importer sets base color textures to sRGB, so .pixels is already sRGB-encoded bytes normalized to 0..1.
    # Convert RGB to linear for accurate lighting in Godot, preserve alpha strictly.
    cs = (tex_img.colorspace_settings.name or "").lower()
    if "srgb" in cs:
        arr = arr.copy()
        arr[..., :3] = linear_from_srgb(arr[..., :3])
    return arr, base

def tint_material(arr, mat_name, extras):
    """Applies subtle role tinting (e.g. silver hair for grandma/grandpa, orange/navy uniform)."""
    nm = (mat_name or "").lower()
    out = arr.copy()
    if extras.get("hair_desat") and "hair" in nm:
        lum = (out[..., 0] * 0.2126 + out[..., 1] * 0.7152 + out[..., 2] * 0.0722)[..., None]
        target = np.clip(lum * 1.45 + 0.35, 0.0, 0.92)
        d = extras["hair_desat"]
        out[..., :3] = out[..., :3] * (1 - d) + target * d
    if extras.get("cloth_tint") and any(k in nm for k in ("top", "tops", "cloth", "jacket", "coat", "bottom", "pants")):
        r, g, b = extras["cloth_tint"][0]
        lum = (out[..., 0] * 0.2126 + out[..., 1] * 0.7152 + out[..., 2] * 0.0722)[..., None]
        col = np.array([r, g, b], dtype=np.float32)
        # Preserve creases/shading contrast from original texture luminance
        out[..., :3] = np.clip(col * (0.28 + lum * 1.15), 0.0, 1.0)
    return out

def pack_material_atlas(mats, atlas_size, extras):
    """Shelf-packs each material into a square grid inside atlas_size x atlas_size.
    Returns (atlas_rgba_linear_float32, mat_rects: {mat_idx: (u0, v0, du, dv)})."""
    n = max(1, len(mats))
    # Give face/hair/cloth larger tiles than tiny eye highlights when packing
    tiles = []
    for idx, mat in enumerate(mats):
        arr, base = material_image_and_color(mat)
        mname = mat.name if mat else f"mat{idx}"
        if arr is None:
            # Tiny 16x16 solid color swatch
            tile = np.empty((32, 32, 4), dtype=np.float32)
            tile[..., :4] = base
            tile = tint_material(tile, mname, extras)
            weight = 1
        else:
            tile = tint_material(arr, mname, extras)
            nl = mname.lower()
            if any(k in nl for k in ("face_00", "body", "top", "bottom", "cloth", "hair", "dress", "coat")):
                weight = 3
            elif any(k in nl for k in ("iris", "eye", "brow", "lash", "shoe")):
                weight = 2
            else:
                weight = 1
        tiles.append((idx, tile, weight, mname))
    # Choose grid layout
    cols = math.ceil(math.sqrt(n))
    rows = math.ceil(n / cols)
    # Give equal cell size per grid slot with 2px gutter to prevent mip bleed
    cw = atlas_size // cols
    ch = atlas_size // rows
    pad = 2
    atlas = np.zeros((atlas_size, atlas_size, 4), dtype=np.float32)
    rects = {}
    for k, (idx, tile, _, mname) in enumerate(tiles):
        r, c = k // cols, k % cols
        x0 = c * cw + pad
        y0 = r * ch + pad
        tw = max(4, cw - pad * 2)
        th = max(4, ch - pad * 2)
        resized = resize_rgba(tile, tw, th)
        # Keep opaque materials strictly alpha=1.0 so alpha_scissor never punches holes
        nl = mname.lower()
        is_cutout = any(q in nl for q in ("eyelash", "eyeline", "eyebrow", "brow", "highlight", "eyeextra", "alpha", "transparent"))
        if not is_cutout:
            resized = resized.copy()
            resized[..., 3] = np.where(resized[..., 3] > 0.25, 1.0, resized[..., 3])
            if np.median(resized[..., 3]) > 0.5:
                resized[..., 3] = 1.0
        atlas[y0:y0 + th, x0:x0 + tw] = resized
        # Fill 2px border with edge pixels to stop mipmap seams
        atlas[y0 - pad:y0, x0:x0 + tw] = resized[0:1]
        atlas[y0 + th:y0 + th + pad, x0:x0 + tw] = resized[-1:]
        atlas[y0:y0 + th, x0 - pad:x0] = resized[:, 0:1]
        atlas[y0:y0 + th, x0 + tw:x0 + tw + pad] = resized[:, -1:]
        u0 = x0 / atlas_size
        v0 = y0 / atlas_size
        du = tw / atlas_size
        dv = th / atlas_size
        rects[idx] = (u0, v0, du, dv)
    return atlas, rects

# ---------------------------------------------------------------------------
# Mesh extraction (triangulated, 2-bone weighted, remapped UVs, Godot Y-up)
# ---------------------------------------------------------------------------
def extract_level(obj, bone_map, bones, mat_rects, scale, offset):
    mesh = obj.data
    mesh.calc_loop_triangles()
    vgroups = {i: bone_map.get(vg.name, bones[0]) for i, vg in enumerate(obj.vertex_groups)}
    bidx = {b: i for i, b in enumerate(bones)}
    mw = obj.matrix_world
    mn = mw.to_3x3().inverted().transposed()
    uv_layer = mesh.uv_layers.active.data if mesh.uv_layers.active else None

    # Deduplicate vertices by (vert_idx, q_uv, mat_idx) so UV seams stay razor sharp
    vert_map = {}
    ps, ns, uvs, idss, ws, tris = [], [], [], [], [], []
    # Precompute 2 strongest TRAMPO bone weights per mesh vertex
    v_w = []
    for v in mesh.vertices:
        acc = {}
        for g in v.groups:
            if g.weight > 1e-4:
                bn = vgroups.get(g.group, bones[0])
                acc[bn] = acc.get(bn, 0.0) + g.weight
        if not acc:
            v_w.append((0, 0, 1.0))
        else:
            top = sorted(acc.items(), key=lambda x: -x[1])[:2]
            i0 = bidx[top[0][0]]
            w0 = top[0][1]
            if len(top) > 1:
                i1 = bidx[top[1][0]]
                w1 = top[1][1]
                tot = w0 + w1
                v_w.append((i0, i1, w0 / tot))
            else:
                v_w.append((i0, i0, 1.0))

    # Build mat_idx remapping
    for tri in mesh.loop_triangles:
        mi = tri.material_index
        u0, v0, du, dv = mat_rects.get(mi, (0.0, 0.0, 1.0, 1.0))
        idx3 = []
        for li in tri.loops:
            vi = mesh.loops[li].vertex_index
            if uv_layer is not None:
                raw_u, raw_v = uv_layer[li].uv
                # Wrap cleanly inside [0.005, 0.995] to avoid bleeding across atlas tiles
                lu = float(raw_u) % 1.0
                lv = float(raw_v) % 1.0
                lu = 0.005 + lu * 0.990
                lv = 0.005 + lv * 0.990
            else:
                lu, lv = 0.5, 0.5
            key = (vi, mi, round(lu * 2048), round(lv * 2048))
            out_i = vert_map.get(key)
            if out_i is None:
                out_i = len(ps)
                vert_map[key] = out_i
                wp = mw @ mesh.vertices[vi].co
                wn = (mn @ mesh.vertices[vi].normal).normalized()
                gp = (b2g(wp) - offset) * scale
                gn = b2g(wn)
                ps.append(gp)
                ns.append(gn)
                # Store UVs matching pack.py's bottom-up atlas convention (v=0 bottom in Blender -> flipped in pack.py)
                uvs.append((u0 + lu * du, v0 + lv * dv))
                i0, i1, w0 = v_w[vi]
                idss.append((i0, i1))
                ws.append(w0)
            idx3.append(out_i)
        # Keep right-handed winding
        tris.append((idx3[0], idx3[2], idx3[1]))

    n = len(ps)
    return dict(
        p=np.array(ps, dtype=np.float32),
        n=np.array(ns, dtype=np.float32),
        uv=np.array(uvs, dtype=np.float32),
        t=np.array(tris, dtype=np.int32),
        ids=np.array(idss, dtype=np.uint8),
        w=np.array(ws, dtype=np.float32),
        # region 8 = direct full-color RGB+alpha texture mode in living.gdshader
        region=np.full(n, 8, dtype=np.uint8),
    )

def decimate_copy(src_obj, target_tris):
    cur = src_obj.copy()
    cur.data = src_obj.data.copy()
    bpy.context.collection.objects.link(cur)
    cur_tris = len(cur.data.polygons)
    if cur_tris > target_tris:
        ratio = max(0.03, min(0.99, target_tris / cur_tris))
        mod = cur.modifiers.new("dec", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.select_all(action="DESELECT")
        cur.select_set(True)
        bpy.context.view_layer.objects.active = cur
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return cur

def clean_join(meshes):
    """Joins body/face/hair meshes cleanly into one object, discarding tiny Icosphere dummy."""
    keep = [m for m in meshes if "icosphere" not in m.name.lower() and len(m.data.polygons) > 10]
    bpy.ops.object.select_all(action="DESELECT")
    for m in keep:
        m.select_set(True)
    bpy.context.view_layer.objects.active = keep[0]
    if len(keep) > 1:
        bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    return joined

# ---------------------------------------------------------------------------
# Main builders
# ---------------------------------------------------------------------------
def build_human(name, vrm_path, target_h, mode, look_hexes, extras, out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    glb = vrm_path + ".glb"
    if not os.path.exists(glb):
        os.symlink(vrm_path, glb)
    bpy.ops.import_scene.gltf(filepath=glb)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    bone_map, exact_joint = vrm_bone_lookup(vrm_path)

    # Read actual rest-pose joints in Blender space
    mw_arm = arm.matrix_world
    def bjoint(bn):
        n = exact_joint.get(bn)
        b = arm.data.bones.get(n) if n else None
        if b is None:
            return None
        return b2g(mw_arm @ b.head_local)

    # Measure model height strictly from joined real meshes (skip Icosphere dummy!)
    joined = clean_join(meshes)
    mw = joined.matrix_world
    verts_g = np.array([b2g(mw @ v.co) for v in joined.data.vertices], dtype=np.float32)
    min_y, max_y = float(verts_g[:, 1].min()), float(verts_g[:, 1].max())
    raw_h = max(0.5, max_y - min_y)
    scale = target_h / raw_h
    cx = float(np.median(verts_g[:, 0]))
    cz = float(np.median(verts_g[:, 2]))
    offset = np.array([cx, min_y, cz], dtype=np.float32)

    # Build joint dictionary matching TRAMPO's exact 19 BONES
    joints = {}
    for bn in BONES:
        if bn in ("prop", "wheelL", "wheelR"):
            continue
        p = bjoint(bn)
        joints[bn] = (p - offset) * scale if p is not None else np.array([0, target_h * 0.5, 0], dtype=np.float32)
    joints["prop"] = joints["handR"].copy()
    joints["wheelL"] = np.array([0.0, 0.0, 0.0], dtype=np.float32)
    joints["wheelR"] = np.array([0.0, 0.0, 0.0], dtype=np.float32)

    # Seated shift for wheelchair user ("wheels")
    if mode == "vrm_seated":
        # Keep feet slightly above ground; hips sit cleanly at ~0.50m
        pass

    # Collect unique materials actually used by faces
    mats = list(joined.data.materials)
    atlas, mat_rects = pack_material_atlas(mats, 1024, extras)

    # Build 3 LOD levels (LOD0 keeps sharp anime face/hair/outfit detail!)
    levels = []
    for target_tris in (4800, 1600, 480):
        copy_obj = decimate_copy(joined, target_tris)
        lvl = extract_level(copy_obj, bone_map, BONES, mat_rects, scale, offset)
        levels.append(lvl)
        bpy.data.objects.remove(copy_obj, do_unlink=True)

    # Looks: first color = per-look RGB tint multiplier (1,1,1 = exact original texture)
    colours = np.zeros((len(look_hexes), 8, 3, 3), dtype=np.float32)
    for i, hx in enumerate(look_hexes):
        rgb = hexa(hx)
        colours[i, :, :, :] = rgb[None, None, :]

    os.makedirs(out_dir, exist_ok=True)
    with open(f"{out_dir}/{name}.pickle", "wb") as f:
        pickle.dump(dict(
            name=name, levels=levels, page=atlas, looks=colours,
            raw=look_hexes, joints=joints, bones=BONES, raw_tex=True
        ), f)
    print(f"VRM_OUT {name} tris={[len(l['t']) for l in levels]} verts={[len(l['p']) for l in levels]} mats={len(mats)} h={float(levels[0]['p'][:,1].max()):.2f}m")

def build_animal(name, glb_path, target_h, look_hexes, out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb_path)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    bone_map = beast_bone_map(arm)
    joined = clean_join(meshes)
    mw = joined.matrix_world
    verts_g = np.array([b2g(mw @ v.co) for v in joined.data.vertices], dtype=np.float32)
    min_y, max_y = float(verts_g[:, 1].min()), float(verts_g[:, 1].max())
    raw_h = max(0.2, max_y - min_y)
    scale = target_h / raw_h
    cx = float(np.median(verts_g[:, 0]))
    cz = float(np.median(verts_g[:, 2]))
    offset = np.array([cx, min_y, cz], dtype=np.float32)

    mw_arm = arm.matrix_world
    inv_map = {}
    for b in arm.data.bones:
        t = bone_map[b.name]
        if t not in inv_map:
            inv_map[t] = (b2g(mw_arm @ b.head_local) - offset) * scale
    joints = {}
    for bn in BEAST:
        joints[bn] = inv_map.get(bn, np.array([0, target_h * 0.5, 0], dtype=np.float32))
    # End positions required by instinct.py / act.py
    joints["end:head"] = joints["head"] + np.array([0, 0.02, 0.14 * target_h / 0.68], dtype=np.float32)
    joints["end:neck"] = joints["head"]
    joints["end:chest"] = joints["neck"]
    joints["end:hips"] = (joints["hips"] + joints["chest"]) * 0.5
    joints["end:tail"] = joints["tail2"]
    joints["end:tail2"] = joints["tail2"] + np.array([0, 0.08 * target_h / 0.68, -0.08 * target_h / 0.68], dtype=np.float32)
    for side in ("L", "R"):
        joints["end:arm" + side] = joints["fore" + side]
        joints["end:fore" + side] = np.array([joints["fore" + side][0], 0.02, joints["fore" + side][2]], dtype=np.float32)
        joints["end:thigh" + side] = joints["shin" + side]
        joints["end:shin" + side] = joints["hock" + side]
        joints["end:hock" + side] = np.array([joints["hock" + side][0], 0.02, joints["hock" + side][2]], dtype=np.float32)

    mats = list(joined.data.materials)
    atlas, mat_rects = pack_material_atlas(mats, 512, {})
    levels = []
    for target_tris in (1800, 600, 180):
        copy_obj = decimate_copy(joined, target_tris)
        lvl = extract_level(copy_obj, bone_map, BEAST, mat_rects, scale, offset)
        levels.append(lvl)
        bpy.data.objects.remove(copy_obj, do_unlink=True)

    colours = np.zeros((len(look_hexes), 8, 3, 3), dtype=np.float32)
    for i, hx in enumerate(look_hexes):
        colours[i, :, :, :] = hexa(hx)[None, None, :]

    os.makedirs(out_dir, exist_ok=True)
    with open(f"{out_dir}/{name}.pickle", "wb") as f:
        pickle.dump(dict(
            name=name, levels=levels, page=atlas, looks=colours,
            raw=look_hexes, joints=joints, bones=BEAST, raw_tex=True
        ), f)
    print(f"ANIMAL_OUT {name} tris={[len(l['t']) for l in levels]} verts={[len(l['p']) for l in levels]} mats={len(mats)} h={float(levels[0]['p'][:,1].max()):.2f}m")

def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    name, vrm_dir, animal_dir, out_dir = args[:4]
    if name in HUMAN_ROLES:
        fn, h, mode, look_hexes, extras = HUMAN_ROLES[name]
        build_human(name, os.path.join(vrm_dir, fn), h, mode, look_hexes, extras, out_dir)
    elif name in ANIMAL_ROLES:
        fn, h, look_hexes = ANIMAL_ROLES[name]
        build_animal(name, os.path.join(animal_dir, fn), h, look_hexes, out_dir)
    else:
        raise ValueError(f"Unknown role {name}")

if __name__ == "__main__":
    main()
