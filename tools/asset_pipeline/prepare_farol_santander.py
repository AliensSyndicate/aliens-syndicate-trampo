"""Prepares the downloaded Trimble 3D Warehouse Edifício Altino Arantes (Farol Santander / Banespa)
model (`altino_opt2.glb`, author FefeTroncoso) for TRAMPO (Godot 4.8 Forward Mobile).

Steps:
  1. Removes the giant flat terrain ground slab, cameras, lights, and unused materials.
  2. Joins geometry, removes duplicate vertices, fixes normals, applies transforms.
  3. Strips ALL raw SketchUp photorealistic textures and remaps every face onto TRAMPO's
     own cohesive Art Deco palette + city_buildings.gdshader piece IDs (COLOR.rgb = tint,
     COLOR.a = piece/255.0, UV0 in metres / 4.0).
  4. Normalizes scale to fit TRAMPO's lot (43 x 47 m, height ~132 m) with origin at base center.
  5. Exports:
       - assets/environment/landmarks/farol_santander/farol_santander.glb (LOD0, LOD1, LOD2)
       - art/marcos/altino.json (for sector baking by tools/roads.gd with zero extra draw calls)

Run:
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
      --python tools/asset_pipeline/prepare_farol_santander.py
"""
import bpy
import bmesh
import json
import math
import os
import sys
from pathlib import Path
from mathutils import Vector, Matrix

ROOT = Path(__file__).resolve().parents[2]
RAW_GLB = ROOT / "build/landmarks_raw/altino_opt2.glb"
BACKUP_JSON = ROOT / "build/landmarks_raw/altino_original.json"
OUT_GLB = ROOT / "assets/environment/landmarks/farol_santander/farol_santander.glb"
OUT_JSON = ROOT / "art/marcos/altino.json"
PREVIEW_PNG = Path(__file__).resolve().parent / "_preview_farol.png"

# TRAMPO piece IDs from world/roads/fronts.gd
PIECE_DECO = 2
PIECE_GRANITO = 22 # Use textured dark stone (PEDRA) instead of office-window GRANITO sheet
PIECE_LAJE = 18
PIECE_LISO = 20
PIECE_VIDRO_LISO = 21
PIECE_PEDRA = 22

# Target TRAMPO lot proportions (matching city_plan.gd: 44x48 m lot)
TARGET_MAX_X = 41.0
TARGET_MAX_Z = 45.0
TARGET_HEIGHT = 132.0

# Cohesive anime-3D/cartoon Art Deco palette (sRGB hex)
COL_LIMESTONE = "ddd3c0"      # warm São Paulo cream limestone shaft
COL_CREAM_TRIM = "eee7d8"     # pilasters, cornices, setbacks
COL_DARK_STONE = "8f877b"     # weathered recess bands
COL_BASE_GRANITE = "5b5652"   # ground-floor granite plinth
COL_GLASS = "324d60"          # reflective tinted Art Deco windows (street_wet reactive)
COL_ROOF = "8d8a84"           # rooftop terrace slabs
COL_METAL = "a4acb4"          # tower spire & antenna
COL_RED_ACCENT = "b53b34"     # Farol Santander / SP flag accent
COL_BRONZE = "6c5a44"         # entrance doors / marquee trim


def hex_to_linear_rgba(h, alpha=1.0):
    def s2l(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0
    return (s2l(r), s2l(g), s2l(b), alpha)


def srgb_rgba(h, alpha=1.0):
    return (int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0, alpha)


def is_ground_slab(obj):
    if obj.type != "MESH":
        return False
    mn = Vector((1e18, 1e18, 1e18))
    mx = Vector((-1e18, -1e18, -1e18))
    for c in obj.bound_box:
        wc = obj.matrix_world @ Vector(c)
        mn = Vector((min(mn.x, wc.x), min(mn.y, wc.y), min(mn.z, wc.z)))
        mx = Vector((max(mx.x, wc.x), max(mx.y, wc.y), max(mx.z, wc.z)))
    sz = mx - mn
    # Reject huge flat ground plane (original is ~147 x 130 m, height < 2 m)
    if max(sz.x, sz.y) > 70.0 and sz.z < 5.0:
        return True
    return False


def classify_face(poly, verts, mat_name, min_z, total_h):
    """Map every SketchUp face onto TRAMPO's cohesive Art Deco palette + piece ID."""
    ml = (mat_name or "").lower()
    center = poly.center
    rel_h = (center.z - min_z) / max(total_h, 1.0)
    nz = poly.normal.z

    # Spire / antenna near very top
    if rel_h > 0.87:
        if "red" in ml or "maroon" in ml:
            return (COL_RED_ACCENT, PIECE_LISO)
        if "black" in ml or "charcoal" in ml:
            return (COL_DARK_STONE, PIECE_LISO)
        return (COL_METAL, PIECE_LISO)

    # Glass / window materials
    if any(k in ml for k in ("glass", "blind", "jean blue", "translucent")):
        return (COL_GLASS, PIECE_VIDRO_LISO)

    # Dark base / charcoal / bronze details
    if any(k in ml for k in ("black", "charcoal", "color_007")):
        if rel_h < 0.14:
            return (COL_BASE_GRANITE, PIECE_GRANITO)
        return (COL_GLASS, PIECE_VIDRO_LISO)

    if any(k in ml for k in ("*1", "brown", "redwood", "golden")):
        return (COL_BRONZE, PIECE_LISO)

    # Horizontal faces: roofs, terraces, ledges
    if abs(nz) > 0.72:
        if rel_h < 0.02:
            return (COL_BASE_GRANITE, PIECE_GRANITO)
        if nz > 0:
            return (COL_ROOF if rel_h > 0.16 else COL_CREAM_TRIM, PIECE_LAJE)
        return (COL_DARK_STONE, PIECE_LISO)

    # Ground-floor base plinth (Art Deco monumental entrance base)
    if rel_h < 0.095:
        if "gray" in ml or "*2" in ml:
            return (COL_BASE_GRANITE, PIECE_GRANITO)
        return (COL_CREAM_TRIM, PIECE_PEDRA)

    # Detect recessed window bays by bounding/material cues or small area verticals
    if any(k in ml for k in ("gray", "*2")):
        return (COL_DARK_STONE, PIECE_PEDRA)

    # Default shaft faces: warm São Paulo Art Deco limestone with subtle trim bands
    if "beige" in ml or "cream" in ml:
        return (COL_CREAM_TRIM, PIECE_PEDRA)
    return (COL_LIMESTONE, PIECE_PEDRA)


def main():
    OUT_GLB.parent.mkdir(parents=True, exist_ok=True)

    # Backup original procedural altino.json once
    if OUT_JSON.exists() and not BACKUP_JSON.exists():
        BACKUP_JSON.parent.mkdir(parents=True, exist_ok=True)
        BACKUP_JSON.write_bytes(OUT_JSON.read_bytes())

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(RAW_GLB))

    # Remove cameras, lights, and ground slab
    removed_slabs = 0
    for obj in list(bpy.data.objects):
        if obj.type in ("CAMERA", "LIGHT"):
            bpy.data.objects.remove(obj, do_unlink=True)
        elif obj.type == "MESH" and is_ground_slab(obj):
            print(f"[remove slab] {obj.name}")
            bpy.data.objects.remove(obj, do_unlink=True)
            removed_slabs += 1

    # Also remove tiny detached ground/snapshot debris outside core tower
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    # Estimate building XY center via polygon-weighted median
    raw_tris = 0
    for o in meshes:
        o.data.calc_loop_triangles()
        raw_tris += len(o.data.loop_triangles)

    # Record original material name per polygon before stripping textures
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Build a single clean mesh preserving material slot names
    # First remove any object whose materials are exclusively Google Earth snapshot
    for o in list(meshes):
        mnames = [m.name.lower() for m in o.data.materials if m]
        if mnames and all(("google earth" in mn or "snapshot" in mn) for mn in mnames):
            bpy.data.objects.remove(o, do_unlink=True)
    # Clear glTF parent transforms while keeping exact world matrices before transform_apply/join
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    for o in meshes:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # Remove any non-tower horizontal objects (wide & flat near ground) AFTER unparenting
    kept = []
    for o in list(meshes):
        zs = [o.matrix_world @ Vector(c) for c in o.bound_box]
        sz_x = max(p.x for p in zs) - min(p.x for p in zs)
        sz_y = max(p.y for p in zs) - min(p.y for p in zs)
        sz_z = max(p.z for p in zs) - min(p.z for p in zs)
        if max(sz_x, sz_y) > 45.0 and sz_z < 5.0:
            print(f"[remove flat obj] {o.name} ({sz_x:.1f}x{sz_y:.1f}x{sz_z:.1f})")
            bpy.data.objects.remove(o, do_unlink=True)
        else:
            kept.append(o)
    meshes = kept
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = "FarolSantander_LOD0"

    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    mat_names = [m.name if m else "" for m in me.materials]

    # Remove only explicit snapshot faces (slab object is already gone!)
    del_faces = []
    for f in bm.faces:
        mn_name = mat_names[f.material_index].lower() if f.material_index < len(mat_names) else ""
        if "google earth" in mn_name or "snapshot" in mn_name:
            del_faces.append(f)
    if del_faces:
        bmesh.ops.delete(bm, geom=del_faces, context='FACES')
        print(f"[remove snapshot faces] {len(del_faces)}")

    # Weld duplicate vertices & recalculate consistent normals
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.02)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()

    # Re-read bounds and normalize origin to base center, scale to TRAMPO lot
    mn = Vector((min(v.co.x for v in me.vertices), min(v.co.y for v in me.vertices), min(v.co.z for v in me.vertices)))
    mx = Vector((max(v.co.x for v in me.vertices), max(v.co.y for v in me.vertices), max(v.co.z for v in me.vertices)))
    sz = mx - mn
    # Uniform XY fit to keep iconic slender proportions, height scaled to TARGET_HEIGHT
    scale_xy = min(TARGET_MAX_X / max(sz.x, 1e-3), TARGET_MAX_Z / max(sz.y, 1e-3))
    scale_z = TARGET_HEIGHT / max(sz.z, 1e-3)
    # Keep proportions harmonious (avoid squashing/stretching)
    scale_xy = min(scale_xy, scale_z * 1.15)
    center_xy = Vector(((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z))
    for v in me.vertices:
        p = v.co - center_xy
        v.co = Vector((p.x * scale_xy, p.y * scale_xy, p.z * scale_z))
    me.update()

    # Recompute exact min/max after scaling
    min_z = min(v.co.z for v in me.vertices)
    max_z = max(v.co.z for v in me.vertices)
    total_h = max_z - min_z
    print(f"[normalized] size=({max(v.co.x for v in me.vertices)-min(v.co.x for v in me.vertices):.2f}, "
          f"{max(v.co.y for v in me.vertices)-min(v.co.y for v in me.vertices):.2f}, {total_h:.2f}) m")

    # Classify every face into TRAMPO's cohesive Art Deco palette + piece ID.
    # Broad vertical shaft faces use TRAMPO's own procedural Art Deco facade texture
    # (PIECE_DECO = layer 2 of cor.png/relevo.png) — authentic São Paulo windows,
    # normal-mapped mullions, crevice AO, roughness, and street_wet-reactive glass!
    # Pilasters, trims, setbacks, plinth, roofs, and spire use PEDRA/GRANITO/LAJE/LISO.
    palette = []
    pal_index = {}
    face_tones = []
    deco_count = 0
    for poly in me.polygons:
        mn_name = mat_names[poly.material_index] if poly.material_index < len(mat_names) else ""
        col_hex, piece_id = classify_face(poly, me.vertices, mn_name, min_z, total_h)
        rel_h = (poly.center.z - min_z) / max(total_h, 1.0)
        # Keep spire clean metal, plinth granite, roofs laje, and authentic glass mats glass.
        # Broad outward-facing shaft walls get TRAMPO's own DECO facade!
        if col_hex == COL_LIMESTONE and abs(poly.normal.z) < 0.25 and 0.095 < rel_h < 0.855:
            if poly.area >= 0.65:
                col_hex, piece_id = ("e6dcc8", PIECE_DECO)
                deco_count += 1
            else:
                col_hex, piece_id = (COL_CREAM_TRIM, PIECE_PEDRA)
        key = (col_hex, piece_id)
        if key not in pal_index:
            pal_index[key] = len(palette)
            palette.append([col_hex, piece_id])
        face_tones.append(pal_index[key])
    print(f"[material remap] deco_faces={deco_count} palette={len(palette)}")

    # Strip ALL original SketchUp materials & images!
    me.materials.clear()
    for im in list(bpy.data.images):
        bpy.data.images.remove(im)
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)

    # Create clean TRAMPO-compatible material slots (for Blender preview + glTF grouping)
    # Single material for Godot Vertex-Color shader!
    trampo_mat = bpy.data.materials.new("TRAMPO_Building_Shared")
    trampo_mat.use_nodes = True
    bsdf = trampo_mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        vcol = trampo_mat.node_tree.nodes.new("ShaderNodeVertexColor")
        vcol.layer_name = "Col"
        trampo_mat.node_tree.links.new(vcol.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.72
    me.materials.append(trampo_mat)
    for poly in me.polygons:
        poly.material_index = 0

    # Write clean metric UV0 (metres / 4.0) and vertex color attribute (COLOR.rgb=tint, COLOR.a=piece/255)
    # Split shared vertices where face tones differ? No — keep clean per-loop color attributes!
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    uv_layer = me.uv_layers.new(name="UVMap")
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    col_attr = me.color_attributes.new(name="Col", type='BYTE_COLOR', domain='CORNER')

    for poly, ti in zip(me.polygons, face_tones):
        col_hex, piece_id = palette[ti]
        r, g, b, _ = srgb_rgba(col_hex)
        # Note: store sRGB-matched vertex color for TRAMPO shader (with piece ID in alpha!)
        rgba = (r, g, b, piece_id / 255.0)
        n = poly.normal
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            co = me.vertices[vi].co
            # Godot world UV convention from landmarks.gd: (x, -z)/4 on flat, (x or y, -z_up)/4 on vertical
            if abs(n.z) > 0.7:
                uv_layer.data[li].uv = (co.x / 4.0, -co.y / 4.0)
            else:
                u = co.x if abs(n.y) > abs(n.x) else -co.y
                uv_layer.data[li].uv = (u / 4.0, co.z / 4.0)
            col_attr.data[li].color = rgba

    # Build LOD0 optimization (keep crisp Art Deco window detail, drop zero-area noise)
    me.calc_loop_triangles()
    print(f"[pre-decimate LOD0] verts={len(me.vertices)} tris={len(me.loop_triangles)}")
    # Note: remove_doubles already ran cleanly; check triangle count and keep crisp!
    lod0_tris = len(me.loop_triangles)
    # Note: store exact vertex color attribute for preview + glTF export
    me.calc_loop_triangles()
    lod0_tris = len(me.loop_triangles)
    points, index, tris_out, tones_out = [], {}, [], []
    # Map polygon index -> face tone
    for lt in me.loop_triangles:
        ti = face_tones[lt.polygon_index]
        for vi in lt.vertices:
            co = me.vertices[vi].co
            # Blender (x, y, z_up) -> Godot (x, z_up, -y)
            gx, gy, gz = round(co.x, 2), round(co.z, 2), round(-co.y, 2)
            key = (gx, gy, gz)
            if key not in index:
                index[key] = len(points) // 3
                points.extend(key)
            tris_out.append(index[key])
        tones_out.append(ti)

    OUT_JSON.write_text(json.dumps({
        "points": points,
        "triangles": tris_out,
        "tones": tones_out,
        "palette": palette,
    }, separators=(",", ":")))
    print(f"[wrote json] {OUT_JSON.name}: verts={len(points)//3} tris={len(tones_out)} palette={len(palette)}")

    # Build LOD1 (~45%) and LOD2 (~20%) copies for the standalone GLB / .tscn
    def make_lod(src, name, ratio, dissolve_deg=0.0):
        dup = src.copy()
        dup.data = src.data.copy()
        dup.name = name
        bpy.context.collection.objects.link(dup)
        bpy.context.view_layer.objects.active = dup
        if dissolve_deg > 0.0:
            bm2 = bmesh.new()
            bm2.from_mesh(dup.data)
            bmesh.ops.remove_doubles(bm2, verts=bm2.verts, dist=0.12)
            bmesh.ops.dissolve_limit(bm2, angle_limit=math.radians(dissolve_deg), verts=bm2.verts, edges=bm2.edges)
            bm2.to_mesh(dup.data)
            bm2.free()
        mod = dup.modifiers.new("Decimate", type='DECIMATE')
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
        dup.data.calc_loop_triangles()
        print(f"  [{name}] verts={len(dup.data.vertices)} tris={len(dup.data.loop_triangles)}")
        return dup

    lod1 = make_lod(obj, "FarolSantander_LOD1", 0.55, dissolve_deg=8.0)
    lod2 = make_lod(obj, "FarolSantander_LOD2", 0.30, dissolve_deg=18.0)

    # Export GLB (Y-up, glTF 2.0, no textures, vertex colors preserved)
    bpy.ops.object.select_all(action='DESELECT')
    for o in (obj, lod1, lod2):
        o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(OUT_GLB),
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_attributes=True,
        export_materials='EXPORT',
        export_cameras=False,
        export_lights=False,
    )
    print(f"[wrote glb] {OUT_GLB} ({OUT_GLB.stat().st_size} bytes)")
    print(f"STATS raw_tris={raw_tris} lod0_tris={lod0_tris} slabs_removed={removed_slabs} palette={palette}")

    # Render quick preview of LOD0 with vertex colors (hide LOD1/LOD2)
    lod1.hide_render = True
    lod2.hide_render = True
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.render.resolution_x = 512
    scene.render.resolution_y = 640
    scene.display.shading.light = 'STUDIO'
    scene.display.shading.color_type = 'VERTEX'
    scene.display.shading.show_cavity = True
    cam_d = bpy.data.cameras.new("Cam")
    cam_o = bpy.data.objects.new("Cam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    scene.camera = cam_o
    center = Vector((0, 0, total_h * 0.48))
    cam_o.location = Vector((125, -145, total_h * 0.62))
    cam_o.rotation_euler = (center - cam_o.location).to_track_quat('-Z', 'Y').to_euler()
    cam_d.clip_end = 1000.0
    scene.render.filepath = str(PREVIEW_PNG)
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
