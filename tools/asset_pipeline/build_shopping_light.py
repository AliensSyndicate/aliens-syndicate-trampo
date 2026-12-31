"""Builds an original, stylized Beaux-Arts / eclectic architectural model of
Shopping Light (Edifício Alexandre Mackenzie, 1929) for TRAMPO (Godot 4.8 Forward Mobile).

Why modeled locally: the Trimble 3D Warehouse model by Panais B. is a 76-triangle blank
box relying on 8 blurry 2009 Street View photos. This original Blender asset matches
TRAMPO's anime-3D/cartoon direction and uses TRAMPO's own city_buildings.gdshader
material layers (PEDRA, GRANITO, LISO, VIDRO_LISO, LAJE, TELHA).

Lot coordinates: center (-361, 27), size 26 x 36 m, facing north (Vector2.UP) toward
Viaduto do Chá, Praça Ramos de Azevedo, and Theatro Municipal.

Exports:
  - assets/environment/landmarks/shopping_light/shopping_light.glb (LOD0, LOD1, LOD2)
  - art/marcos/shopping_light.json (for sector baking by tools/roads.gd)

Run:
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
      --python tools/asset_pipeline/build_shopping_light.py
"""
import bpy
import bmesh
import json
import math
from pathlib import Path
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
OUT_GLB = ROOT / "assets/environment/landmarks/shopping_light/shopping_light.glb"
OUT_JSON = ROOT / "art/marcos/shopping_light.json"
PREVIEW_PNG = Path(__file__).resolve().parent / "_preview_shopping_light.png"

# TRAMPO piece IDs (world/roads/fronts.gd)
PIECE_GRANITO = 22 # Use textured dark stone (PEDRA) instead of office-window GRANITO sheet
PIECE_LAJE = 18
PIECE_TELHA = 19
PIECE_LISO = 20
PIECE_VIDRO_LISO = 21
PIECE_PEDRA = 22

# Palette (vibrant warm São Paulo historic limestone, Beaux-Arts bronze & sky-reflective vitrines)
PALETTE = [
    ["e8d2a7", PIECE_PEDRA],       # 0: warm golden-ochre São Paulo historic limestone
    ["f4ebd6", PIECE_LISO],        # 1: bright cream classical cornices, pilasters & parapet
    ["5d544c", PIECE_GRANITO],     # 2: dark granite base plinth
    ["2a4c64", PIECE_VIDRO_LISO],  # 3: reflective vitrines & arched windows
    ["4e86a6", PIECE_VIDRO_LISO],  # 4: sunlit central skylight atrium glass
    ["7f5e3f", PIECE_LISO],        # 5: warm bronze marquee & portal frames
    ["8c867c", PIECE_LAJE],        # 6: flat roof terrace / penthouse concrete
    ["b53a32", PIECE_LISO],        # 7: vibrant burgundy-red historic fascia accent
    ["e0b854", PIECE_LISO],        # 8: warm gold trim / clock medallion
    ["42706b", PIECE_TELHA],       # 9: oxidized copper-green Beaux-Arts turrets
]

# Dimensions in metres (Blender Z-up, front looks to -Y so glTF export faces +Z!)
W = 22.0       # X width (fits cleanly inside Block 42 north end: 23 m lot)
D = 30.5       # Y depth (32 m lot)
CHAMFER = 3.2  # Iconic angled corners toward Viaduto do Chá / Xavier de Toledo
H_BASE = 5.4   # Tall ground-floor commercial arcade
H_FLOOR = 3.3  # 5 classical upper stories
FLOORS = 5
H_MAIN = H_BASE + H_FLOOR * FLOORS  # 21.9 m
H_ATTIC = 2.6  # Balustrade parapet & attic cornice -> 24.5 m total


class Builder:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.tones = []

    def quad(self, p0, p1, p2, p3, tone):
        base = len(self.verts)
        self.verts.extend([p0, p1, p2, p3])
        self.faces.append((base, base + 1, base + 2, base + 3))
        self.tones.append(tone)

    def tri(self, p0, p1, p2, tone):
        base = len(self.verts)
        self.verts.extend([p0, p1, p2])
        self.faces.append((base, base + 1, base + 2))
        self.tones.append(tone)

    def box(self, cx, cy, z0, z1, sx, sy, tone, top_tone=None):
        hx, hy = sx * 0.5, sy * 0.5
        a = Vector((cx - hx, cy - hy, z0))
        b = Vector((cx + hx, cy - hy, z0))
        c = Vector((cx + hx, cy + hy, z0))
        d = Vector((cx - hx, cy + hy, z0))
        e = Vector((cx - hx, cy - hy, z1))
        f = Vector((cx + hx, cy - hy, z1))
        g = Vector((cx + hx, cy + hy, z1))
        h = Vector((cx - hx, cy + hy, z1))
        tt = tone if top_tone is None else top_tone
        self.quad(a, b, f, e, tone)  # front (-Y)
        self.quad(b, c, g, f, tone)  # right (+X)
        self.quad(c, d, h, g, tone)  # back (+Y)
        self.quad(d, a, e, h, tone)  # left (-X)
        self.quad(e, f, g, h, tt)    # top (+Z)

    def wall_panel(self, p0_xy, p1_xy, z0, z1, out_n, depth, tone, sides=True):
        """Extrude a rectangular relief panel outward along out_n (no hidden back face!)."""
        off = Vector((out_n.x * depth, out_n.y * depth, 0.0))
        a = Vector((p0_xy.x, p0_xy.y, z0))
        b = Vector((p1_xy.x, p1_xy.y, z0))
        c = Vector((p1_xy.x, p1_xy.y, z1))
        d = Vector((p0_xy.x, p0_xy.y, z1))
        a2, b2, c2, d2 = a + off, b + off, c + off, d + off
        self.quad(a2, b2, c2, d2, tone)
        if depth > 0.08 and sides:
            self.quad(d2, c2, c, d, tone)
            self.quad(a, b, b2, a2, tone)
            self.quad(a, a2, d2, d, tone)
            self.quad(b2, b, c, c2, tone)

    def chamfered_prism(self, w, d, ch, z0, z1, wall_tone, top_tone):
        hw, hd = w * 0.5, d * 0.5
        # Counter-clockwise viewed from top (+Z)
        ring = [
            Vector((-hw + ch, -hd, 0)),
            Vector((hw - ch, -hd, 0)),
            Vector((hw, -hd + ch, 0)),
            Vector((hw, hd - ch, 0)),
            Vector((hw - ch, hd, 0)),
            Vector((-hw + ch, hd, 0)),
            Vector((-hw, hd - ch, 0)),
            Vector((-hw, -hd + ch, 0)),
        ]
        n = len(ring)
        for i in range(n):
            p = ring[i]
            q = ring[(i + 1) % n]
            self.quad(
                Vector((p.x, p.y, z0)),
                Vector((q.x, q.y, z0)),
                Vector((q.x, q.y, z1)),
                Vector((p.x, p.y, z1)),
                wall_tone,
            )
        # Top cap (tri fan around center)
        if top_tone is not None:
            ct = Vector((0, 0, z1))
            for i in range(n):
                p = ring[i]
                q = ring[(i + 1) % n]
                self.tri(Vector((p.x, p.y, z1)), Vector((q.x, q.y, z1)), ct, top_tone)
        return ring


def build_facade_details(bld, p0, p1, is_front=False, detail_level=2):
    """Adds pilasters, tall ground-floor vitrines, cornices, and 5 upper stories of windows."""
    edge = p1 - p0
    length = edge.length
    if length < 1.0:
        return
    u = edge.normalized()
    # Outward normal (ring is CCW viewed from +Z, so right-hand normal (u.y, -u.x))
    out_n = Vector((u.y, -u.x, 0.0)).normalized()

    bays = max(1, round(length / 4.1))
    bay_w = length / bays

    # Ground-floor vitrine openings + bronze canopy marquee on main facades
    for i in range(bays):
        s0 = i * bay_w + 0.55
        s1 = (i + 1) * bay_w - 0.55
        if s1 <= s0:
            continue
        q0 = p0 + u * s0
        q1 = p0 + u * s1
        # Dark glass vitrine (clean 0.14m offset prevents z-fighting on mobile depth buffer)
        bld.wall_panel(q0, q1, 0.65, H_BASE - 0.85, out_n, 0.14, 3)
        if detail_level >= 1:
            # Classical arched crown moulding above each arcade bay
            bld.wall_panel(q0 - u * 0.14, q1 + u * 0.14, H_BASE - 0.85, H_BASE - 0.45, out_n, 0.28, 1)
            # Central vertical mullion
            mid = (q0 + q1) * 0.5
            bld.wall_panel(mid - u * 0.08, mid + u * 0.08, 0.65, H_BASE - 0.85, out_n, 0.20, 5)

    # Grand marquee on north front (Viaduto do Chá)
    if is_front and length > 8.0:
        mq0 = p0 + u * (length * 0.22)
        mq1 = p0 + u * (length * 0.78)
        bld.wall_panel(mq0, mq1, H_BASE - 0.25, H_BASE + 0.25, out_n, 1.55, 5)
        bld.wall_panel(mq0 + u * 0.4, mq1 - u * 0.4, H_BASE + 0.28, H_BASE + 1.15, out_n, 0.45, 7)
        bld.wall_panel(mq0 + u * 1.1, mq1 - u * 1.1, H_BASE + 0.45, H_BASE + 0.98, out_n, 0.52, 8)

    # Classical vertical pilasters between window bays
    if detail_level >= 1:
        for i in range(bays + 1):
            s = i * bay_w
            w_p = 0.34 if (i == 0 or i == bays) else 0.26
            a = p0 + u * max(0.0, s - w_p)
            b = p0 + u * min(length, s + w_p)
            bld.wall_panel(a, b, 0.0, H_MAIN + 0.2, out_n, 0.34 if detail_level >= 2 else 0.22, 1)

    # Upper stories: recessed reflective windows + window sills + mullions
    for fl in range(FLOORS):
        fz0 = H_BASE + fl * H_FLOOR + 0.75
        fz1 = H_BASE + (fl + 1) * H_FLOOR - 0.55
        for i in range(bays):
            s0 = i * bay_w + 0.72
            s1 = (i + 1) * bay_w - 0.72
            if s1 <= s0:
                continue
            q0 = p0 + u * s0
            q1 = p0 + u * s1
            bld.wall_panel(q0, q1, fz0, fz1, out_n, 0.13, 3)
            if detail_level >= 2:
                # Stone window sill & lintel
                bld.wall_panel(q0 - u * 0.15, q1 + u * 0.15, fz0 - 0.20, fz0, out_n, 0.28, 1)
                bld.wall_panel(q0 - u * 0.12, q1 + u * 0.12, fz1, fz1 + 0.24, out_n, 0.26, 1)
                # Horizontal glazing bar & vertical mullion
                mid = (q0 + q1) * 0.5
                bld.wall_panel(mid - u * 0.06, mid + u * 0.06, fz0, fz1, out_n, 0.19, 1)
                # Small Beaux-Arts balcony railing on 2nd and 4th floors
                if fl in (1, 3):
                    bld.wall_panel(q0 - u * 0.12, q1 + u * 0.12, fz0, fz0 + 0.62, out_n, 0.40, 5)


def build_model(name, detail_level=2):
    bld = Builder()
    # Ground granite plinth + main limestone block
    bld.chamfered_prism(W + 0.5, D + 0.5, CHAMFER, 0.0, 0.85, 2, 2)
    ring = bld.chamfered_prism(W, D, CHAMFER, 0.85, H_MAIN, 0, 6)

    # Prominent classical cornice bands (stringcourses)
    bld.chamfered_prism(W + 0.9, D + 0.9, CHAMFER, H_BASE - 0.35, H_BASE + 0.18, 1, 1)
    bld.chamfered_prism(W + 0.55, D + 0.55, CHAMFER, H_BASE + H_FLOOR * 2 - 0.2, H_BASE + H_FLOOR * 2 + 0.12, 1, 1)
    bld.chamfered_prism(W + 1.3, D + 1.3, CHAMFER, H_MAIN - 0.5, H_MAIN + 0.45, 1, 6)

    # Attic balustrade parapet + oxidized copper corner mansard caps
    parapet_h = H_MAIN + H_ATTIC * 0.72
    bld.chamfered_prism(W + 0.2, D + 0.2, CHAMFER, H_MAIN + 0.45, parapet_h, 0, 6)
    bld.chamfered_prism(W + 0.65, D + 0.65, CHAMFER, parapet_h, parapet_h + 0.38, 1, 6)

    # Corner Beaux-Arts copper-green domes / turrets (inset cleanly inside chamfered roof)
    if detail_level >= 1:
        for sx in (-1, 1):
            for sy in (-1, 1):
                cx = sx * (W * 0.5 - CHAMFER * 1.15)
                cy = sy * (D * 0.5 - CHAMFER * 1.15)
                bld.box(cx, cy, parapet_h + 0.38, parapet_h + 2.2, 3.0, 3.0, 1, 9)
                bld.box(cx, cy, parapet_h + 2.2, parapet_h + 3.4, 2.2, 2.2, 9, 9)
                if detail_level >= 2:
                    bld.box(cx, cy, parapet_h + 3.4, parapet_h + 4.3, 0.45, 0.45, 8, 8)

    # Central historic glass skylight atrium + rooftop mechanical penthouse
    bld.box(0.0, 1.5, parapet_h + 0.38, parapet_h + 1.65, 11.5, 15.0, 1, 4)
    bld.box(0.0, 9.5, parapet_h + 0.38, parapet_h + 3.1, 8.5, 5.5, 6, 6)
    # Front Viaduto do Chá classical pediment crown with gold medallion
    bld.box(0.0, -D * 0.5 + 0.9, parapet_h + 0.38, parapet_h + 2.5, 8.8, 1.8, 1, 9)
    bld.box(0.0, -D * 0.5 + 0.02, parapet_h + 0.85, parapet_h + 2.15, 2.4, 0.4, 8, 8)

    # Facade details on all 8 sides of the chamfered prism
    n = len(ring)
    for i in range(n):
        p0 = ring[i]
        p1 = ring[(i + 1) % n]
        # Edge 0 is the north front facing Viaduto do Chá (-Y in Blender -> +Z in Godot)
        build_facade_details(bld, p0, p1, is_front=(i == 0), detail_level=detail_level)

    # Create Blender mesh object
    me = bpy.data.meshes.new(name)
    me.from_pydata(bld.verts, [], bld.faces)
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)

    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()

    # Shared TRAMPO vertex-color material
    mat = bpy.data.materials.get("TRAMPO_Building_Shared")
    if mat is None:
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

    for poly, ti in zip(me.polygons, bld.tones):
        col_hex, piece_id = PALETTE[ti]
        r = int(col_hex[0:2], 16) / 255.0
        g = int(col_hex[2:4], 16) / 255.0
        b = int(col_hex[4:6], 16) / 255.0
        rgba = (r, g, b, piece_id / 255.0)
        nvec = poly.normal
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            if abs(nvec.z) > 0.7:
                uv_layer.data[li].uv = (co.x / 4.0, -co.y / 4.0)
            else:
                uval = co.x if abs(nvec.y) > abs(nvec.x) else -co.y
                uv_layer.data[li].uv = (uval / 4.0, co.z / 4.0)
            col_attr.data[li].color = rgba

    me.calc_loop_triangles()
    print(f"[{name}] verts={len(me.vertices)} tris={len(me.loop_triangles)}")
    return obj, bld.tones


def main():
    OUT_GLB.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)

    lod0, tones0 = build_model("ShoppingLight_LOD0", detail_level=2)
    lod1, _ = build_model("ShoppingLight_LOD1", detail_level=1)
    lod2, _ = build_model("ShoppingLight_LOD2", detail_level=0)

    # Export JSON for tools/roads.gd (exact Godot Y-up, front towards +Z!)
    me = lod0.data
    me.calc_loop_triangles()
    points, index, tris_out, tones_out = [], {}, [], []
    for lt in me.loop_triangles:
        ti = tones0[lt.polygon_index]
        for vi in lt.vertices:
            co = me.vertices[vi].co
            # Blender (x, y, z_up) -> Godot (x, z_up, -y): front (-Y in Blender) faces +Z in Godot!
            key = (round(co.x, 2), round(co.z, 2), round(-co.y, 2))
            if key not in index:
                index[key] = len(points) // 3
                points.extend(key)
            tris_out.append(index[key])
        tones_out.append(ti)

    OUT_JSON.write_text(json.dumps({
        "points": points,
        "triangles": tris_out,
        "tones": tones_out,
        "palette": PALETTE,
    }, separators=(",", ":")))
    print(f"[wrote json] {OUT_JSON}: verts={len(points)//3} tris={len(tones_out)}")

    # Export GLB with LOD0, LOD1, LOD2
    bpy.ops.object.select_all(action='DESELECT')
    for o in (lod0, lod1, lod2):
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

    # Quick preview render
    lod1.hide_render = True
    lod2.hide_render = True
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_WORKBENCH'
    scene.render.resolution_x = 512
    scene.render.resolution_y = 384
    scene.display.shading.light = 'STUDIO'
    scene.display.shading.color_type = 'VERTEX'
    scene.display.shading.show_cavity = True
    cam_d = bpy.data.cameras.new("Cam")
    cam_o = bpy.data.objects.new("Cam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    scene.camera = cam_o
    center = Vector((0, 0, H_MAIN * 0.5))
    cam_o.location = Vector((34, -46, 26))
    cam_o.rotation_euler = (center - cam_o.location).to_track_quat('-Z', 'Y').to_euler()
    scene.render.filepath = str(PREVIEW_PNG)
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
