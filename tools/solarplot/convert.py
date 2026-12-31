# blender --background --python tools/solarplot/convert.py
# centro.obj (solarplot.art, (c) OpenStreetMap contributors, ODbL) -> centro.glb + two previews.
import bpy, os, math, mathutils
HERE = os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.wm.obj_import(filepath=os.path.join(HERE, "centro.obj"), forward_axis='NEGATIVE_Z', up_axis='Y')
COLORS = {"terrain": (0.23,0.21,0.18), "roads": (0.035,0.037,0.042), "buildings": (0.55,0.5,0.43),
          "roofs": (0.45,0.14,0.08), "green": (0.08,0.22,0.04), "water": (0.03,0.14,0.25),
          "tree_crowns": (0.05,0.17,0.03), "tree_trunks": (0.09,0.05,0.025)}
for o in list(bpy.data.objects):
    box = [o.matrix_world @ mathutils.Vector(c) for c in o.bound_box]
    print("OBJ", o.name, len(o.data.polygons), [round(min(p[i] for p in box)) for i in range(3)], [round(max(p[i] for p in box)) for i in range(3)])
    if o.name not in COLORS:
        bpy.data.objects.remove(o); continue
    m = bpy.data.materials.new(o.name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*COLORS[o.name], 1); b.inputs["Roughness"].default_value = 0.9
    m.diffuse_color = (*COLORS[o.name], 1)
    o.data.materials.clear(); o.data.materials.append(m)
bpy.data.objects["roads"].location.z += 0.06  # they z-fight with the terrain
bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "centro.glb"), export_format='GLB')
t = bpy.data.objects["terrain"]
box = [t.matrix_world @ mathutils.Vector(c) for c in t.bound_box]
mid = sum(box, mathutils.Vector()) / 8
s = bpy.context.scene
s.render.engine = 'BLENDER_WORKBENCH'
s.display.shading.light = 'STUDIO'; s.display.shading.color_type = 'MATERIAL'
s.display.shading.show_shadows = True; s.display.shading.show_cavity = True
s.view_settings.view_transform = 'Standard'
s.view_settings.exposure = 0.9
s.render.resolution_x, s.render.resolution_y = 1800, 1200
cam = bpy.data.cameras.new("c"); cam.lens = 45; cam.clip_end = 20000
c = bpy.data.objects.new("c", cam); s.collection.objects.link(c); s.camera = c
for name, offset in (("vista_geral", (0,-1500,1300)), ("vista_perto", (60,-420,260))):
    c.location = mid + mathutils.Vector(offset)
    c.rotation_euler = (-mathutils.Vector(offset)).to_track_quat('-Z','Y').to_euler()
    s.render.filepath = os.path.join(HERE, name + ".png"); bpy.ops.render.render(write_still=True)
