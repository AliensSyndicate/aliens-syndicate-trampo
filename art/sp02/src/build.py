"""Generate SP02 (~3 km² condensed São Paulo map).

Run via:
  /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python-exit-code 1 --python art/sp02/src/build.py -- [all|draft|<CameraName>...]
"""
import bpy, json, sys
from math import pi, radians
from mathutils import Vector
from pathlib import Path
from random import Random

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
SP01_SRC = ROOT.parent / 'sp01' / 'src'
sys.path[:0] = [str(HERE), str(SP01_SRC)]
sys.dont_write_bytecode = True

args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []

bpy.ops.wm.read_factory_settings(use_empty=True)

from mesh import Mesh
import materiais  # patches Mesh.place with metric UVs and creates PBR materials + HDRI
import plano
import ruas
import centro
import historico
import paulista
import bairros

BUILDERS = {
    # Historico
    'se': historico.se,
    'theatro': historico.theatro,
    'mosteiro': historico.mosteiro,
    'patio': historico.patio,
    'francisco': historico.francisco,
    'patriarca': historico.patriarca,
    # Paulista
    'masp': paulista.masp,
    'fiesp': paulista.fiesp,
    'nacional': paulista.nacional,
    'trianon': paulista.trianon,
    'mirante': paulista.mirante,
    'copan': paulista.copan,
    'italia': paulista.italia,
    # Centro / Luz / Liberdade
    'mercadao': centro.mercadao,
    'martinelli': centro.martinelli,
    'altino': centro.altino,
    'rock': centro.rock,
    'liberdade': centro.liberdade,
    'luz': centro.luz,
    'pinacoteca': centro.pinacoteca,
    'terminal': centro.terminal,
    # Bairros / Pracas / Comércio
    'bandeira': bairros.bandeira,
    'republica': bairros.republica,
    'roosevelt': bairros.roosevelt,
    'orione': bairros.orione,
    'bixiga': bairros.bixiga,
    'imposto': bairros.imposto,
    'comercio': bairros.comercio,
    'esquina': bairros.esquina,
}


def sector_for_lot(i, j):
    if j <= 7:
        return 'paulista'
    if i <= 5:
        return 'republica'
    if i <= 9 and j <= 14:
        return 'historico'
    return 'centro'


sc = bpy.context.scene
sc.unit_settings.system = 'METRIC'
sc.unit_settings.scale_length = 1.0
sc.name = 'TRAMPO • São Paulo SP02'


def coll(name):
    c = bpy.data.collections.new(name)
    sc.collection.children.link(c)
    return c


SECTOR_NAMES = ['vias', 'paulista', 'republica', 'historico', 'centro', 'borda', 'horizonte']
sectors = {n: coll(n) for n in SECTOR_NAMES}

# 1. Streets, viaducts, tunnel portals, bridges & lot pavements
g_vias = Mesh()
for i in range(plano.W + 1):
    for j in range(plano.H):
        ruas.vertical(g_vias, i, j)
for j in range(plano.H + 1):
    for i in range(plano.W):
        ruas.horizontal(g_vias, i, j)
ruas.bridges(g_vias)

# Ground skirt under entire city so no void ever shows through slopes/tunnels
g_vias.gloss = 0
g_vias.quad([(-1600, -1800, -14), (1600, -1800, -14), (1600, 1800, -14), (-1600, 1800, -14)], '6e7378')

# 2. Lots: landmarks + generic city blocks
block_meshes = {k: Mesh() for k in ['paulista', 'republica', 'historico', 'centro']}
rng = Random(2026)
landmarks_meta = []

for i in range(plano.W):
    for j in range(plano.H):
        u0, v0, u1, v1 = ruas.lot_surface(g_vias, i, j)
        sec = sector_for_lot(i, j)
        if (i, j) in plano.LOTS:
            title, key, qturn = plano.LOTS[(i, j)]
            fn = BUILDERS[key]
            g_lot = Mesh()
            fn(g_lot)
            cx, cy = plano.xy(i + 0.5, j + 0.5)
            cz = plano.level(j + 0.5)
            angle = qturn * pi * 0.5
            g_lot.place(f'Marco_{key}', sectors[sec], (cx, cy, cz), angle)
            landmarks_meta.append({
                'key': key,
                'name': title,
                'sector': sec,
                'grid': [i, j],
                'blender_xyz': [round(cx, 2), round(cy, 2), round(cz, 2)],
                # glTF Y-up (Godot): x -> x, z -> y, y -> -z
                'godot_xyz': [round(cx, 2), round(cz, 2), round(-cy, 2)],
            })
        elif not plano.valley(i, j):
            k = plano.alley(i, j)
            bairros.city_block(block_meshes[sec], u0, v0, u1, v1, i, j, k, rng)

g_vias.place('Malha_Viaria', sectors['vias'])
for sec, gm in block_meshes.items():
    gm.place(f'Quadras_{sec}', sectors[sec])

# 3. Metrô accesses, perimeter boundaries & distant skyline
g_borda = Mesh()
g_horiz = Mesh()
bairros.boundaries_and_skyline(g_borda, g_horiz)
metro_meta = []
for name, mi, mj in plano.METRO:
    mx, my = plano.xy(mi + 0.12, mj + 0.12)
    mz = plano.level(mj + 0.12)
    bairros.metro_access(g_borda, name, mx, my, mz)
    metro_meta.append({'name': name, 'godot_xyz': [round(mx, 2), round(mz, 2), round(-my, 2)]})

g_borda.place('Bordas_e_Metro', sectors['borda'])
g_horiz.place('Horizonte_SP', sectors['horizonte'])

# 4. Studio lighting with our procedural HDRI sky + golden São Paulo sun
camcoll = coll('Estudio')
sc.world = bpy.data.worlds.new('Ceu_HDRI')
sc.world.use_nodes = True
wnodes = sc.world.node_tree.nodes
wlinks = sc.world.node_tree.links
wnodes.clear()
w_out = wnodes.new('ShaderNodeOutputWorld')
w_bg = wnodes.new('ShaderNodeBackground')
w_bg.inputs['Strength'].default_value = 1.0
w_env = wnodes.new('ShaderNodeTexEnvironment')
hdri_path = ROOT / 'materiais' / 'ceu_sp_hdri.hdr'
w_env.image = bpy.data.images.load(str(hdri_path))
wlinks.new(w_env.outputs['Color'], w_bg.inputs['Color'])
wlinks.new(w_bg.outputs['Background'], w_out.inputs['Surface'])

sun = bpy.data.lights.new('Sol_SP', 'SUN')
sun.energy = 3.8
sun.color = (1.0, 0.90, 0.74)
sun.angle = radians(3.5)
lamp = bpy.data.objects.new('Sol_SP', sun)
camcoll.objects.link(lamp)
lamp.location = (-180, -240, 320)
lamp.rotation_euler = (-lamp.location).to_track_quat('-Z', 'Y').to_euler()


def camera(name, pos, aim, lens=28, ortho=None):
    data = bpy.data.cameras.new(name)
    obj = bpy.data.objects.new(name, data)
    camcoll.objects.link(obj)
    obj.location = pos
    obj.rotation_euler = (Vector(aim) - obj.location).to_track_quat('-Z', 'Y').to_euler()
    data.clip_end = 3500
    data.lens = lens
    if ortho:
        data.type = 'ORTHO'
        data.ortho_scale = ortho
    return obj


def _pt(u, v, dz=0.0):
    x, y = plano.xy(u, v)
    return (x, y, plano.level(v) + dz)


cams = [
    camera('Paulista', _pt(2.6, 2.0, 14), _pt(4.5, 2.2, 16), 24),
    camera('Anhangabau', _pt(6.6, 10.6, 22), _pt(6.8, 13.5, 8), 24),
    camera('Se', _pt(8.5, 8.8, 18), _pt(8.5, 10.5, 14), 26),
    camera('Mercadao', _pt(10.6, 13.0, 22), _pt(11.5, 14.5, 10), 26),
    camera('Planta', (0, 0, 2200), (0, 0, 0), ortho=2300),
]
sc.camera = cams[0]
sc.render.engine = 'CYCLES'
sc.cycles.device = 'CPU'
sc.cycles.samples = 8
sc.cycles.use_denoising = True
sc.cycles.max_bounces = 3
sc.render.resolution_x = 1280
sc.render.resolution_y = 720
sc.render.resolution_percentage = 100
sc.render.image_settings.file_format = 'PNG'
sc.view_settings.view_transform = 'AgX'
sc.view_settings.look = 'AgX - Medium High Contrast'
bpy.context.preferences.filepaths.save_version = 0

report = {}
for key, c in sectors.items():
    tris = sum(len(o.data.loop_triangles) for o in c.objects if o.type == 'MESH')
    report[key] = {'objects': len(c.objects), 'triangles': tris}
print('SP02_SECTORS', report, flush=True)

glb_dir = ROOT / 'glb'
glb_dir.mkdir(parents=True, exist_ok=True)
vistas_dir = ROOT / 'vistas'
vistas_dir.mkdir(parents=True, exist_ok=True)

if 'draft' not in args:
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / 'SP02.blend'), compress=True)
    for key, c in sectors.items():
        bpy.ops.object.select_all(action='DESELECT')
        for obj in c.objects:
            obj.select_set(True)
        out = glb_dir / f'{key}.glb'
        bpy.ops.export_scene.gltf(
            filepath=str(out),
            export_format='GLB',
            use_selection=True,
            export_yup=True,
            export_texcoords=True,
            export_normals=True,
            export_vertex_color='ACTIVE',
            export_materials='EXPORT',
            export_cameras=False,
            export_lights=False,
            export_animations=False,
        )
        report[key]['bytes'] = out.stat().st_size

    net = plano.network()
    # Save street network & full inventory for Godot gameplay / traffic / inspection
    (ROOT / 'inventario.json').write_text(json.dumps({
        'area_m': [plano.W * plano.DX, plano.H * plano.DY],
        'area_km2': round((plano.W * plano.DX * plano.H * plano.DY) / 1e6, 2),
        'street_segments': len(net),
        'sectors': report,
        'landmarks': landmarks_meta,
        'metro': metro_meta,
        'special': [
            {
                'name': name,
                'godot_xyz': [round(plano.xy(u, v)[0], 2), round(plano.level(v), 2), round(-plano.xy(u, v)[1], 2)],
            }
            for name, u, v in plano.SPECIAL
        ],
    }, indent=2, ensure_ascii=False))
    (glb_dir / 'inventario.json').write_text((ROOT / 'inventario.json').read_text())
    (glb_dir / 'ceu_sp_hdri.hdr').write_bytes(hdri_path.read_bytes())

if 'draft' in args:
    sc.cycles.samples = 2
    sc.render.resolution_percentage = 50

for cam in cams:
    if cam.name in args or 'all' in args:
        sc.camera = cam
        sc.render.filepath = str(vistas_dir / f'{cam.name}.png')
        bpy.ops.render.render(write_still=True)
