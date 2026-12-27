"""Generate SP01. Run via Blender --background --factory-startup --python."""
import bpy,json,sys,os
from math import pi,radians
from mathutils import Vector
from pathlib import Path
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
sys.dont_write_bytecode=True
ROOT=HERE.parent
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
survey=json.loads((HERE/'survey.json').read_text())
bpy.ops.wm.read_factory_settings(use_empty=True)
from mesh import Mesh
from facades import building
from urban import grade,props,streets,gardens,detail,wires
import cinema,galeria,skyline

sc=bpy.context.scene
sc.unit_settings.system='METRIC'
sc.unit_settings.scale_length=1.0
sc.name='TRAMPO • Centro SP01'
def coll(name):
    c=bpy.data.collections.new(name)
    sc.collection.children.link(c)
    return c

sectors={n:coll(n) for n in ['pista','noroeste','nordeste','sudoeste','sudeste','entorno','horizonte','estudo']}
streets(survey,sectors['pista'])
props(survey,sectors['estudo'])
detail(sectors['estudo'])
wires(sectors['estudo'])
gardens(sectors['estudo'])
sites=[]
for num,(x,z,w,d,floors) in enumerate(survey['towers']):
    y=-z
    sector=(("noroeste" if x<0 else "nordeste") if y>0 else ("sudoeste" if x<0 else "sudeste"))
    near=abs(x)<90 and abs(y)<150
    if not near: sector='entorno'
    label='Lote'
    angle=0
    if (x,y)==(21,20):
        label='Cine Aurora'
        g=Mesh()
        cinema.build(g)
    elif (x,y)==(-40,109):
        label='Galeria do Sol'
        g=Mesh()
        galeria.build(g)
    elif (x,y)==(0,177):
        label='Torre do Vale'
        g=skyline.spire()
    else:
        if abs(x) in (21,59,104):
            # Face the nearer road.
            angle=(-1 if x>0 else 1)*pi/2
            if abs(x)==59: angle=-angle
            w,d=d,w
        elif y<0: angle=pi
        style=(num+num//4+num//11)%4 if near else [0,2,3][num%3]
        g=building(w,d,floors,num,style,near)
    obj=g.place('%03d %s'%(num,label),sectors[sector],(x,y,grade(y)),angle)
    sites.append({'id':num,'sector':sector,'model':obj.name,'godot_xyz':[x,grade(y),z],'blockout_floors':floors})
skyline.viaduct().place('Viaduto da Colina',sectors['entorno'],(0,157,5))
skyline.sweep().place('Edifício Onda',sectors['horizonte'],(92,227,0),-.16)
skyline.backdrop().place('Silhuetas distantes',sectors['horizonte'])
camcoll=coll('Estúdio')
sc.world=bpy.data.worlds.new('Céu')

world=sc.world.node_tree
bg=world.nodes.get('Background')
bg.inputs[0].default_value=(.49,.67,.91,1)
# Keep sky colour independent of the diffuse fill.
nodes=world.nodes
links=world.links
mix=nodes.new("ShaderNodeMixShader")
mix.location=(90,150)
path=nodes.new("ShaderNodeLightPath")
path.location=(-550,450)
sky=nodes.new("ShaderNodeBackground")
sky.location=(-190,250)
sky.inputs[0].default_value=(.245,.62,1.24,1)
sky.inputs[1].default_value=1.15
links.new(path.outputs["Is Camera Ray"],mix.inputs[0])
links.new(bg.outputs[0],mix.inputs[1])
links.new(sky.outputs[0],mix.inputs[2])
links.new(mix.outputs[0],nodes.get("World Output").inputs[0])
bg.inputs[1].default_value=.78
sun=bpy.data.lights.new('Sol','SUN')
sun.energy=4.0
sun.color=(1,.87,.68)
sun.angle=radians(6)
lamp=bpy.data.objects.new('Sol da manhã',sun)
camcoll.objects.link(lamp)
lamp.location=(-38,-75,114)
lamp.rotation_euler=(-lamp.location).to_track_quat('-Z','Y').to_euler()
def camera(name,pos,aim,lens=32,ortho=None):
    data=bpy.data.cameras.new(name)
    obj=bpy.data.objects.new(name,data)
    camcoll.objects.link(obj)
    obj.location=pos
    obj.rotation_euler=(Vector(aim)-obj.location).to_track_quat('-Z','Y').to_euler()
    data.clip_end=1300
    data.lens=lens
    if ortho:
        data.type='ORTHO'
        data.ortho_scale=ortho
    return obj

cams=[
 camera('Avenida',(2.0,-39,3.3),(-.5,24,10.25),26),
 camera('Aurora',(-6.9,-6.8,6),(13,16,11.75),24),
 camera('Conjunto',(-215,-295,358),(0,9,9),ortho=491),
 camera('Galeria',(-40,78,11),(-40,102,16),16),
 camera('Centro',(-33,-82,80),(3,33,13),35),
 camera('Curva',(53,191,18),(99,223,34),23),
 camera('Viaduto',(-11,124,9),(8,161,14),29),
 camera('Planta',(0,0,485),(0,0,0),ortho=336),
]
cams[-1].rotation_euler = (0,0,pi/2)
sc.camera=cams[0]
sc.render.engine='CYCLES'
sc.cycles.device='CPU'
sc.cycles.samples=12
sc.cycles.use_denoising=True
sc.cycles.max_bounces=3
sc.render.resolution_x=1600
sc.render.resolution_y=960
sc.render.resolution_percentage=100
sc.render.image_settings.file_format='PNG'
sc.view_settings.view_transform='AgX'
sc.view_settings.look='AgX - Medium High Contrast'
sc.render.filepath='//vistas/Avenida.png'
bpy.context.preferences.filepaths.save_version=0
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        v=area.spaces.active
        v.clip_end=1600
        v.region_3d.view_distance=196
        v.region_3d.view_rotation=cams[4].rotation_euler.to_quaternion()
        v.region_3d.view_location=(0,16,12)
        v.shading.color_type='VERTEX'
        v.shading.show_cavity=True
        v.overlay.show_overlays=False
report={}
for key,c in sectors.items():
    report[key]={'objects':len(c.objects),'triangles':sum(len(o.data.loop_triangles) for o in c.objects)}
print('SECTORS',report,flush=True)
if 'draft' not in args:
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'SP01.blend'),compress=True)
    for key,c in sectors.items():
        bpy.ops.object.select_all(action='DESELECT')
        for obj in c.objects: obj.select_set(True)
        out=ROOT/'glb'/(key+'.glb')
        bpy.ops.export_scene.gltf(filepath=str(out),export_format='GLB',use_selection=True,
            export_yup=True,export_texcoords=False,export_normals=True,export_vertex_color='ACTIVE',
            export_cameras=False,export_lights=False,export_animations=False,export_attributes=False)
        report[key]['bytes']=out.stat().st_size
    (ROOT/'inventario.json').write_text(json.dumps({'sectors':report,'sites':sites},indent=2,ensure_ascii=False))
if 'draft' in args:
    sc.cycles.samples=2
    sc.render.resolution_percentage=50
for cam in cams:
    if cam.name in args or 'all' in args:
        # Isolate the drivable neighbourhood for plan and axonometric plates.
        cut=cam.name in ['Conjunto','Planta']
        for key in ['entorno','horizonte']:
            sectors[key].hide_render=cut
        bpy.data.objects['Embasamento'].hide_render=cut
        sc.render.film_transparent=cut
        sc.camera=cam
        sc.render.filepath=str(ROOT/'vistas'/(cam.name+'.png'))
        bpy.ops.render.render(write_still=True)
