import bpy,sys
sys.path[:0]=['src','../sp01/src']
import materiais
from mesh import Mesh
bpy.ops.wm.read_factory_settings(use_empty=True) if False else None
g=Mesh()
g.gloss=4
g.box((0,0,0),(4,4,4),'ffee00')
o=g.place('test',bpy.context.collection)
bpy.ops.object.select_all(action='DESELECT')
o.select_set(True)
bpy.ops.export_scene.gltf(filepath='/tmp/sp02-preview.glb',export_format='GLB',use_selection=True,export_vertex_color='ACTIVE',export_animations=False)
