"""Upgrades TRAMPO's existing procedural landmark JSONs (Catedral da Sé, MASP, Copan)
into standardized glTF 2.0 GLB assets with LOD0/LOD1/LOD2 and enriches their palette
piece IDs so they pick up TRAMPO's normal-mapped stone, granite, concrete, and
weather-reactive reflective glass layers from world/materials/city_buildings.gdshader.

Original JSON backups are preserved in work/landmarks_raw/*_original.json.

Run:
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
      --python tools/asset_pipeline/export_existing_marcos.py
"""
import bpy
import bmesh
import json
from pathlib import Path
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
MARCOS = ROOT / "art/marcos"
BACKUP = ROOT / "build/landmarks_raw"
OUT_BASE = ROOT / "assets/environment/landmarks"

# TRAMPO piece IDs (world/roads/fronts.gd)
PIECE_GRANITO = 22 # Use textured dark stone (PEDRA) instead of office-window GRANITO sheet
PIECE_LAJE = 18
PIECE_TELHA = 19
PIECE_LISO = 20
PIECE_VIDRO_LISO = 21
PIECE_PEDRA = 22

TARGETS = {
    "se": ("cathedral_se", "CathedralSe"),
    "masp": ("masp", "MASP"),
    "copan": ("copan", "Copan"),
}


def upgrade_piece(hex_col, old_flag, landmark_key):
    """Assign rich TRAMPO material layers matching each landmark's real architecture."""
    if int(old_flag) == 1:
        return PIECE_VIDRO_LISO
    r = int(hex_col[0:2], 16)
    g = int(hex_col[2:4], 16)
    b = int(hex_col[4:6], 16)
    lum = (r * 0.299 + g * 0.587 + b * 0.114) / 255.0

    if landmark_key == "se":
        # Copper-green oxidized dome/roof -> TELHA texture subtlety or smooth copper
        if g > r + 15 and b > r + 15:
            return PIECE_LISO
        # Warm stone masonry & dark granite base
        if lum < 0.36:
            return PIECE_GRANITO
        return PIECE_PEDRA
    if landmark_key == "masp":
        # Iconic bold red concrete porticos -> smooth painted concrete (preserve saturated red!)
        if r > g + 45 and r > b + 45:
            return PIECE_LISO
        if lum < 0.35:
            return PIECE_GRANITO
        return PIECE_PEDRA
    if landmark_key == "copan":
        # Iconic modernist concrete brise-soleil & dark base
        if lum < 0.34:
            return PIECE_GRANITO
        if lum > 0.72:
            return PIECE_LISO
        return PIECE_PEDRA
    return PIECE_LISO


def process_one(src_key, folder_name, node_prefix):
    json_path = MARCOS / f"{src_key}.json"
    backup_path = BACKUP / f"{src_key}_original.json"
    BACKUP.mkdir(parents=True, exist_ok=True)
    if not backup_path.exists():
        backup_path.write_bytes(json_path.read_bytes())

    data = json.loads(backup_path.read_text())
    # Upgrade palette piece IDs while keeping TRAMPO's vibrant original colors!
    new_palette = [[c, upgrade_piece(c, m, src_key)] for c, m in data["palette"]]
    data["palette"] = new_palette
    json_path.write_text(json.dumps(data, separators=(",", ":")))

    # Build Blender mesh (Godot X, Y_up, Z -> Blender X, -Z, Y_up)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    pts = data["points"]
    tris = data["triangles"]
    tones = data["tones"]

    bverts = [(pts[i], -pts[i + 2], pts[i + 1]) for i in range(0, len(pts), 3)]
    bfaces = [(tris[i], tris[i + 1], tris[i + 2]) for i in range(0, len(tris), 3)]

    me = bpy.data.meshes.new(f"{node_prefix}_LOD0")
    me.from_pydata(bverts, [], bfaces)
    obj = bpy.data.objects.new(f"{node_prefix}_LOD0", me)
    bpy.context.collection.objects.link(obj)

    # Shift origin cleanly to base center
    min_x = min(v.co.x for v in me.vertices)
    max_x = max(v.co.x for v in me.vertices)
    min_y = min(v.co.y for v in me.vertices)
    max_y = max(v.co.y for v in me.vertices)
    min_z = min(v.co.z for v in me.vertices)
    off = Vector(((min_x + max_x) * 0.5, (min_y + max_y) * 0.5, min_z))
    for v in me.vertices:
        v.co -= off
    me.update()

    # Shared TRAMPO vertex-color material
    mat = bpy.data.materials.new("TRAMPO_Building_Shared")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        vcol = mat.node_tree.nodes.new("ShaderNodeVertexColor")
        vcol.layer_name = "Col"
        mat.node_tree.links.new(vcol.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.72
    me.materials.append(mat)

    uv_layer = me.uv_layers.new(name="UVMap")
    col_attr = me.color_attributes.new(name="Col", type='BYTE_COLOR', domain='CORNER')

    for poly, ti in zip(me.polygons, tones):
        hex_col, piece_id = new_palette[ti]
        r = int(hex_col[0:2], 16) / 255.0
        g = int(hex_col[2:4], 16) / 255.0
        b = int(hex_col[4:6], 16) / 255.0
        rgba = (r, g, b, piece_id / 255.0)
        n = poly.normal
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            if abs(n.z) > 0.7:
                uv_layer.data[li].uv = (co.x / 4.0, -co.y / 4.0)
            else:
                uval = co.x if abs(n.y) > abs(n.x) else -co.y
                uv_layer.data[li].uv = (uval / 4.0, co.z / 4.0)
            col_attr.data[li].color = rgba

    # Build LOD1 and LOD2 copies
    def make_lod(name, ratio):
        dup = obj.copy()
        dup.data = obj.data.copy()
        dup.name = name
        bpy.context.collection.objects.link(dup)
        mod = dup.modifiers.new("Decimate", type='DECIMATE')
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = dup
        bpy.ops.object.modifier_apply(modifier=mod.name)
        dup.data.calc_loop_triangles()
        return dup

    lod1 = make_lod(f"{node_prefix}_LOD1", 0.55)
    lod2 = make_lod(f"{node_prefix}_LOD2", 0.25)

    out_glb = OUT_BASE / folder_name / f"{folder_name}.glb"
    out_glb.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for o in (obj, lod1, lod2):
        o.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_glb),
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
    me.calc_loop_triangles()
    print(f"[{folder_name}] LOD0={len(me.loop_triangles)} LOD1={len(lod1.data.loop_triangles)} LOD2={len(lod2.data.loop_triangles)} size={out_glb.stat().st_size}B")


def main():
    for src_key, (folder, prefix) in TARGETS.items():
        process_one(src_key, folder, prefix)


if __name__ == "__main__":
    main()
