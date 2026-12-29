"""Offline Blender baker for TRAMPO's standardized vehicle fleet.

Converts selected models from AWBMECREATIONS (GLB), Cosmo Art Free (GLB), and
DesignerSoup Vol. 1 (FBX) into build/fleet_src/baked.json with:
- Normalized orientation: -Z forward, +Y up, +X right in Godot
- Scaled proportionally to TRAMPO's collision categories (CAR / VAN)
- Centered on X/Z with bottom of tires at -target_h/2
- Semantic material role per triangle in UV.x (matching vehicle_master.gdshader)
- Normalized vehicle height in UV.y (0..1, for standardized Brazilian liveries)
- 3 LOD levels (LOD0, LOD1 ~50%, LOD2 ~22%)
"""

import json
import math
import os
from collections import Counter
from pathlib import Path

import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "build" / "fleet_src"
OUT = SRC / "baked.json"

# Standardized real-world target dimensions in Godot (X=width, Y=height, Z=length).
# Shared by BOTH player vehicles (world/vehicles/*.tres) and NPC traffic so every
# vehicle in TRAMPO belongs to one coherent scale.
TARGET_SIZES = {
    "HATCH":   (1.82, 1.48, 4.10),
    "CLASSIC": (1.82, 1.48, 4.25),
    "SEDAN":   (1.84, 1.48, 4.35),
    "MUSCLE":  (1.86, 1.38, 4.30),
    "SPORT":   (1.90, 1.30, 4.35),
    "SUV":     (1.88, 1.72, 4.45),
    "PICKUP":  (1.90, 1.70, 4.50),
    "VAN":     (2.00, 2.15, 5.15),
}

# Max allowed per-axis deviation from uniform scale so wheels remain round.
MAX_AXIS_STRETCH = 1.18

# Semantic roles (must match world/materials/vehicle_materials.gd & vehicle_master.gdshader)
ROLE_BODY = 0.00
ROLE_GLASS = 0.10
ROLE_TIRE = 0.20
ROLE_RIM = 0.30
ROLE_TRIM = 0.40
ROLE_HEADLIGHT = 0.50
ROLE_TAILLIGHT = 0.60
ROLE_REVERSE = 0.70
ROLE_BLINKER = 0.80
ROLE_SIREN_RED = 0.90
ROLE_SIREN_BLUE = 0.95
ROLE_ACCENT = 1.00

MODELS = [
    # AWBMECREATIONS (reference style; front = -Y in Blender)
    ("awbme_hatch",   "awbme", "awbme/extracted_glb/Glb/Hatchback Car_15.glb", "HATCH",   180.0, False, 0),
    ("awbme_classic", "awbme", "awbme/extracted_glb/Glb/Classic Car_9.glb",    "CLASSIC", 180.0, False, 0),
    ("awbme_muscle",  "awbme", "awbme/extracted_glb/Glb/N_Muscle Car_10.glb",  "MUSCLE",  180.0, False, 0),
    ("awbme_sport",   "awbme", "awbme/extracted_glb/Glb/Sport Car_39.glb",     "SPORT",   180.0, False, 0),
    ("awbme_pickup",  "awbme", "awbme/extracted_glb/Glb/Pick Up_11.glb",       "PICKUP",  180.0, False, 0),
    ("awbme_van",     "awbme", "awbme/extracted_glb/Glb/N Van_10.glb",         "VAN",     180.0, False, 0),
    ("awbme_police",  "awbme", "awbme/extracted_glb/Glb/Police Car N_4.glb",   "SEDAN",   180.0, True,  0),
    # Cosmo Art Free (CC0; front = -Y in Blender)
    ("cosmo_mobil",   "cosmo", "cosmo/extracted_free/lowpoly_cars_free/GLTF/mobil.glb",  "SEDAN",  180.0, False, 0),
    ("cosmo_rally",   "cosmo", "cosmo/extracted_free/lowpoly_cars_free/GLTF/rally.glb",  "HATCH",  180.0, False, 0),
    ("cosmo_coupe",   "cosmo", "cosmo/extracted_free/lowpoly_cars_free/GLTF/coupe.glb",  "MUSCLE", 180.0, False, 0),
    ("cosmo_jeep",    "cosmo", "cosmo/extracted_free/lowpoly_cars_free/GLTF/jeep.glb",   "SUV",    180.0, False, 0),
    ("cosmo_kamaro",  "cosmo", "cosmo/extracted_free/lowpoly_cars_free/GLTF/kamaro.glb", "MUSCLE", 180.0, False, 0),
    ("cosmo_italia",  "cosmo", "cosmo/extracted_free/lowpoly_cars_free/GLTF/italia.glb", "SPORT",  180.0, False, 0),
    ("cosmo_ghini",   "cosmo", "cosmo/extracted_free/lowpoly_cars_free/GLTF/ghini.glb",  "SPORT",  180.0, False, 0),
    ("cosmo_fenyr",   "cosmo", "cosmo/extracted_free/lowpoly_cars_free/GLTF/fenyr.glb",  "SPORT",  180.0, False, 0),
    ("cosmo_lamb",    "cosmo", "cosmo/extracted_free/lowpoly_cars_free/GLTF/lamb.glb",   "SPORT",  180.0, False, 0),
    ("cosmo_van",     "cosmo", "cosmo/extracted_free/lowpoly_cars_free/GLTF/van.glb",    "VAN",    180.0, False, 0),
    ("cosmo_police",  "cosmo", "cosmo/extracted_free/lowpoly_cars_free/GLTF/police.glb", "SEDAN",  180.0, True,  0),
    # DesignerSoup Volume 1 (front = -X in Blender; decimate LOD0 for mobile parity)
    ("ds_beatall",       "designersoup", "designersoup/extracted_main/Beatall.fbx",          "CLASSIC", -90.0, False, 2400),
    ("ds_landyroamer",   "designersoup", "designersoup/extracted_main/Landyroamer.fbx",      "SUV",     -90.0, False, 2600),
    ("ds_pickup",        "designersoup", "designersoup/extracted_main/Toyoyo Highlight.fbx", "PICKUP",  -90.0, False, 2800),
    ("ds_classic_sport", "designersoup", "designersoup/extracted_main/Tristar Racer.fbx",    "SPORT",   -90.0, False, 2400),
]

PALETTE_PATHS = {
    "awbme": SRC / "awbme/extracted_glb/Glb/Texture/Color.png",
    "cosmo": SRC / "cosmo/extracted_free/lowpoly_cars_free/texture-palette.png",
    "designersoup": SRC / "designersoup/extracted_main/Beatall.fbm/387359c5580f06c08c266126b3b46db47e48ba44.png",
}


def load_palette(path):
    im = bpy.data.images.load(str(path))
    w, h = im.size
    px = np.array(im.pixels[:], dtype=np.float32).reshape((h, w, 4))[:, :, :3]
    return px


def sample_rgb(img, uv):
    h, w, _ = img.shape
    u = float(uv[0]) % 1.0
    v = float(uv[1]) % 1.0
    x = min(w - 1, max(0, int(u * w)))
    y = min(h - 1, max(0, int(v * h)))
    return (float(img[y, x, 0]), float(img[y, x, 1]), float(img[y, x, 2]))


def lum(c):
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def sat(c):
    mx = max(c)
    mn = min(c)
    return (mx - mn) / max(mx, 1e-4)


def col_dist(a, b):
    return math.sqrt((a[0]-b[0])**2 + (a[1]-b[1])**2 + (a[2]-b[2])**2)


def is_wheel_name(name):
    n = name.lower()
    return "wheel" in n or "tire" in n or "tyre" in n


def rot_z(v, deg):
    r = math.radians(deg)
    ca, sa = math.cos(r), math.sin(r)
    return (v[0] * ca - v[1] * sa, v[0] * sa + v[1] * ca, v[2])


def to_godot(v):
    # Blender (X-right, Y-forward, Z-up) -> Godot (X-right, Y-up, Z-back/-Z-forward)
    return (v[0], v[2], -v[1])


def classify_face(rgb, mat_name, is_wheel, is_police, z_norm, y_norm, body_rgb):
    """Assign standardized semantic role based on pack material, color, and position."""
    m = mat_name.lower()
    l = lum(rgb)
    s = sat(rgb)
    r, g, b = rgb

    # Wheels: tire rubber (dark matte) vs alloy rim (brighter)
    if is_wheel:
        return ROLE_TIRE if l < 0.36 else ROLE_RIM

    # Explicit glass material
    if "glass" in m:
        return ROLE_GLASS

    # Explicit emissive / light materials
    if "bloom" in m or "light" in m or "emm" in m:
        if is_police and y_norm > 0.82:
            if b > r + 0.12:
                return ROLE_SIREN_BLUE
            if r > b + 0.12:
                return ROLE_SIREN_RED
        # Amber blinkers
        if r > 0.65 and 0.25 < g < 0.72 and b < 0.30:
            return ROLE_BLINKER
        # Rear red taillights
        if z_norm > 0.15 and r > 0.55 and g < 0.35 and b < 0.35:
            return ROLE_TAILLIGHT
        # Front warm white headlights
        if z_norm < -0.15 and l > 0.50:
            return ROLE_HEADLIGHT
        # Rear bright white reverse / plate light
        if z_norm > 0.25 and l > 0.70 and s < 0.25:
            return ROLE_REVERSE
        return ROLE_HEADLIGHT if z_norm < 0 else ROLE_TAILLIGHT

    # Police roof lightbar fallback even if packed in main atlas
    if is_police and y_norm > 0.84:
        if b > 0.45 and b > r + 0.15:
            return ROLE_SIREN_BLUE
        if r > 0.45 and r > b + 0.15:
            return ROLE_SIREN_RED

    # Tinted blue-grey glass swatch (AWBME Color.png ~ 0.28, 0.35, 0.41)
    if "awbme" in m and abs(r - 0.28) < 0.08 and abs(g - 0.35) < 0.08 and abs(b - 0.41) < 0.08:
        return ROLE_GLASS
    if 0.14 <= l <= 0.40 and b > r + 0.05 and b > g and y_norm > 0.44 and s < 0.48:
        return ROLE_GLASS

    # Dark/mid neutral plastics: bumpers, grilles, underbody, mirrors, window frames
    if s < 0.14 and l < 0.55:
        if col_dist(rgb, body_rgb) < 0.16 and sat(body_rgb) < 0.14 and l > 0.38:
            return ROLE_BODY
        return ROLE_TRIM

    # Police cars keep white upper panels as BODY and dark as TRIM automatically
    if is_police and s < 0.14 and l >= 0.55:
        return ROLE_BODY

    # Dominant painted body color (and closely related gradient shades)
    if col_dist(rgb, body_rgb) < 0.32:
        return ROLE_BODY

    # Bright neutral chrome/silver/white accents (roof, grille chrome, decals)
    if s < 0.14 and l >= 0.55:
        return ROLE_ACCENT

    # Any other saturated painted panel becomes BODY so the car unifies cleanly under dynamic paint
    if s >= 0.14 and y_norm > 0.20:
        return ROLE_BODY

    return ROLE_TRIM if l < 0.40 else ROLE_ACCENT


def bake_model(model_id, pack, rel_path, category, rot_deg, is_police, lod0_cap, palettes):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    full_path = SRC / rel_path
    if full_path.suffix.lower() == ".glb":
        bpy.ops.import_scene.gltf(filepath=str(full_path))
    else:
        bpy.ops.import_scene.fbx(filepath=str(full_path))
    bpy.context.view_layer.update()

    img = palettes[pack]
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    # Skip stray decals/aerial if extremely small
    keep = []
    for o in objs:
        if len(o.data.polygons) == 0:
            continue
        if o.name.lower() in ("ariel", "aerial"):
            continue
        keep.append(o)

    # First pass: compute rotated world bounds and dominant body color
    mn = [1e9, 1e9, 1e9]
    mx = [-1e9, -1e9, -1e9]
    color_votes = Counter()
    for o in keep:
        mw = o.matrix_world
        wheel = is_wheel_name(o.name)
        m = o.data
        uv_layer = m.uv_layers.active.data if m.uv_layers.active else None
        for v in m.vertices:
            gp = to_godot(rot_z(mw @ v.co, rot_deg))
            for i in range(3):
                mn[i] = min(mn[i], gp[i])
                mx[i] = max(mx[i], gp[i])
        if wheel:
            continue
        for poly in m.polygons:
            mat_name = ""
            if poly.material_index < len(o.material_slots) and o.material_slots[poly.material_index].material:
                mat_name = o.material_slots[poly.material_index].material.name
            ml = mat_name.lower()
            if "glass" in ml or "bloom" in ml or "light" in ml or "emm" in ml:
                continue
            if uv_layer:
                uvs = [uv_layer[li].uv for li in poly.loop_indices]
                uv_avg = (sum(u[0] for u in uvs)/len(uvs), sum(u[1] for u in uvs)/len(uvs))
                rgb = sample_rgb(img, uv_avg)
            else:
                rgb = (0.7, 0.2, 0.2)
            # Prefer saturated painted panels when voting for the main body paint
            if lum(rgb) > 0.14:
                key = (round(rgb[0] * 12), round(rgb[1] * 12), round(rgb[2] * 12))
                w_vote = poly.area * (0.25 + sat(rgb) * 5.0)
                if sat(rgb) < 0.14 and lum(rgb) < 0.55:
                    w_vote *= 0.1
                color_votes[key] += w_vote

    if color_votes:
        dom = color_votes.most_common(1)[0][0]
        body_rgb = (dom[0] / 12.0, dom[1] / 12.0, dom[2] / 12.0)
    else:
        body_rgb = (0.7, 0.2, 0.2)

    raw_size = [mx[i] - mn[i] for i in range(3)]
    raw_center = [(mx[i] + mn[i]) * 0.5 for i in range(3)]
    tw, th, tl = TARGET_SIZES[category]
    # Exact standardized fit with clamped per-axis deviation so proportions harmonize
    # across all packs AND wheels stay circular.
    sx = tw / max(raw_size[0], 1e-4)
    sy = th / max(raw_size[1], 1e-4)
    sz = tl / max(raw_size[2], 1e-4)
    # Fit X strictly to target width (minor width scaling never distorts side-view wheels).
    # Keep Y (height) and Z (length) within MAX_AXIS_STRETCH so wheels stay circular.
    base_yz = (sy * sz) ** 0.5
    s_y = max(base_yz / MAX_AXIS_STRETCH, min(base_yz * MAX_AXIS_STRETCH, sy))
    s_z = max(base_yz / MAX_AXIS_STRETCH, min(base_yz * MAX_AXIS_STRETCH, sz))
    s_x = sx
    scale_vec = (s_x, s_y, s_z)
    final_w = raw_size[0] * s_x
    final_h = raw_size[1] * s_y
    final_l = raw_size[2] * s_z
    # Origin sits flush on the GROUND (Y = 0.0) in baked space; traffic_body.gd and car.gd
    # position cleanly relative to ground/collider using the mesh AABB.
    y_offset = 0.0

    # Also promote upper-shell TRIM/ACCENT to BODY if a car's original paint was monochrome (e.g. coupe/ghini/classic_sport)
    body_count = 0
    for o in keep:
        if is_wheel_name(o.name):
            continue
        m = o.data
        uv_layer = m.uv_layers.active.data if m.uv_layers.active else None
        for poly in m.polygons:
            mat_name = ""
            if poly.material_index < len(o.material_slots) and o.material_slots[poly.material_index].material:
                mat_name = o.material_slots[poly.material_index].material.name
            if uv_layer:
                uvs = [uv_layer[li].uv for li in poly.loop_indices]
                rgb = sample_rgb(img, (sum(u[0] for u in uvs)/len(uvs), sum(u[1] for u in uvs)/len(uvs)))
            else:
                rgb = body_rgb
            cg = to_godot(rot_z(o.matrix_world @ poly.center, rot_deg))
            yn = (cg[1] - mn[1]) / max(raw_size[1], 1e-4)
            zn = (cg[2] - raw_center[2]) / max(raw_size[2] * 0.5, 1e-4)
            if classify_face(rgb, mat_name + (" " + pack if pack == "awbme" else ""), False, is_police, zn, yn, body_rgb) == ROLE_BODY:
                body_count += 1
    promote_dark_body = body_count < 140

    def extract_object_tris(target_objs, decimate_ratio=1.0, role_lookup=None):
        """Returns compact vertices/indices dicts for a given LOD."""
        # Collect per-face triangles with role assigned BEFORE decimation if needed
        verts_map = {}
        indices = []
        role_counts = Counter()

        for o in target_objs:
            dup = o.copy()
            dup.data = o.data.copy()
            bpy.context.scene.collection.objects.link(dup)
            if decimate_ratio < 0.999:
                mod = dup.modifiers.new("Dec", "DECIMATE")
                mod.ratio = max(0.08, decimate_ratio)
                mod.use_collapse_triangulate = True
                bpy.context.view_layer.update()
                dg = bpy.context.evaluated_depsgraph_get()
                eval_obj = dup.evaluated_get(dg)
                mesh = eval_obj.to_mesh()
            else:
                mesh = dup.data
                eval_obj = dup

            mesh.calc_loop_triangles()
            uv_layer = mesh.uv_layers.active.data if mesh.uv_layers.active else None
            normals = mesh.corner_normals
            mw = o.matrix_world
            wheel = is_wheel_name(o.name)

            for tri in mesh.loop_triangles:
                poly = mesh.polygons[tri.polygon_index]
                mat_name = ""
                if poly.material_index < len(o.material_slots) and o.material_slots[poly.material_index].material:
                    mat_name = o.material_slots[poly.material_index].material.name
                # Sample average triangle UV & center
                a, b, c = tri.loops
                if uv_layer:
                    u_avg = (uv_layer[a].uv[0] + uv_layer[b].uv[0] + uv_layer[c].uv[0]) / 3.0
                    v_avg = (uv_layer[a].uv[1] + uv_layer[b].uv[1] + uv_layer[c].uv[1]) / 3.0
                    rgb = sample_rgb(img, (u_avg, v_avg))
                else:
                    rgb = body_rgb

                center_b = mw @ poly.center
                cg = to_godot(rot_z(center_b, rot_deg))
                y_norm = (cg[1] - mn[1]) / max(raw_size[1], 1e-4)
                z_norm = (cg[2] - raw_center[2]) / max(raw_size[2] * 0.5, 1e-4)
                role = classify_face(rgb, mat_name + (" " + pack if pack == "awbme" else ""), wheel, is_police, z_norm, y_norm, body_rgb)
                if promote_dark_body and not wheel and role == ROLE_TRIM and y_norm > 0.24 and lum(rgb) > 0.14:
                    role = ROLE_BODY
                role_counts[role] += 1

                # Reverse winding (a, c, b) for Godot clockwise front faces
                for li in (a, c, b):
                    vi = mesh.loops[li].vertex_index
                    pb = mw @ mesh.vertices[vi].co
                    pg = to_godot(rot_z(pb, rot_deg))
                    px = max(-tw * 0.52, min(tw * 0.52, (pg[0] - raw_center[0]) * scale_vec[0]))
                    py = max(0.0, min(th * 1.05, (pg[1] - mn[1]) * scale_vec[1] + y_offset))
                    pz = max(-tl * 0.52, min(tl * 0.52, (pg[2] - raw_center[2]) * scale_vec[2]))
                    hn = (pg[1] - mn[1]) / max(raw_size[1], 1e-4)
                    # Corner normal rotated into Godot space (inverse-transpose for non-uniform scale)
                    nb = (mw.to_3x3() @ normals[li].vector).normalized()
                    ng_raw = to_godot(rot_z(nb, rot_deg))
                    ngx = ng_raw[0] / scale_vec[0]
                    ngy = ng_raw[1] / scale_vec[1]
                    ngz = ng_raw[2] / scale_vec[2]
                    nlen = math.sqrt(ngx*ngx + ngy*ngy + ngz*ngz) or 1.0
                    ng = (ngx / nlen, ngy / nlen, ngz / nlen)
                    key = (
                        round(px, 4), round(py, 4), round(pz, 4),
                        round(ng[0], 3), round(ng[1], 3), round(ng[2], 3),
                        round(role, 3), round(min(1.0, max(0.0, hn)), 3),
                    )
                    idx = verts_map.get(key)
                    if idx is None:
                        idx = len(verts_map)
                        verts_map[key] = idx
                    indices.append(idx)

            if decimate_ratio < 0.999:
                eval_obj.to_mesh_clear()
            bpy.data.objects.remove(dup, do_unlink=True)

        return {"v": [list(k) for k in verts_map.keys()], "i": indices}, role_counts

    total_tris = 0
    for o in keep:
        o.data.calc_loop_triangles()
        total_tris += len(o.data.loop_triangles)
    r0 = min(1.0, lod0_cap / max(total_tris, 1)) if lod0_cap > 0 else 1.0
    lod0, rc = extract_object_tris(keep, r0)
    lod1, _ = extract_object_tris(keep, r0 * 0.50)
    lod2, _ = extract_object_tris(keep, r0 * 0.24)

    t0, t1, t2 = len(lod0["i"]) // 3, len(lod1["i"]) // 3, len(lod2["i"]) // 3
    yz_ratio = max(s_y, s_z) / min(s_y, s_z)
    print(f"{model_id:18s} {category:7s} LODs [{t0:4d},{t1:4d},{t2:4d}] size=({final_w:.2f},{final_h:.2f},{final_l:.2f}) target=({tw:.2f},{th:.2f},{tl:.2f}) yz={yz_ratio:.2f}")
    return {
        "id": model_id,
        "pack": pack,
        "category": category,
        "size": [round(final_w, 3), round(final_h, 3), round(final_l, 3)],
        "levels": [lod0, lod1, lod2],
    }


def main():
    palettes = {k: load_palette(p) for k, p in PALETTE_PATHS.items()}
    out = {}
    for spec in MODELS:
        model_id, pack, rel_path, category, rot_deg, is_police, lod0_cap = spec
        out[model_id] = bake_model(model_id, pack, rel_path, category, rot_deg, is_police, lod0_cap, palettes)
    OUT.write_text(json.dumps(out, separators=(",", ":")), encoding="utf-8")
    print(f"Wrote {len(out)} normalized vehicles to {OUT} ({OUT.stat().st_size / 1024 / 1024:.2f} MB)")


if __name__ == "__main__":
    main()
