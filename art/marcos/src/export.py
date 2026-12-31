"""Takes the landmarks modelled for SP02 (art/sp02/src) out of their old lots: without
ground, trees and benches, which belong to the map. Run with Blender in background:
  Blender --background --factory-startup --python art/marcos/src/export.py [-- name ...]
Writes art/marcos/<name>.json: triangles with a colour and a surface, in metres, the
front towards +Z, y upwards, as Godot has them. world/roads/landmarks.gd puts them in."""
import bpy, json, sys
from pathlib import Path
HERE = Path(__file__).resolve().parent
ART = HERE.parents[1]
sys.path[:0] = [str(HERE), str(ART / 'sp02/src'), str(ART / 'sp01/src')]
sys.dont_write_bytecode = True
bpy.ops.wm.read_factory_settings(use_empty=True)
from mathutils import Vector
from mathutils.geometry import tessellate_polygon
from mesh import Mesh
import historico, paulista, centro, bairros

nothing = lambda *a, **k: None
for module in (historico, paulista, centro, bairros):
    for name in ('_forecourt', '_palm', '_plant', '_planter', '_bench', '_tree', '_ground', '_plaza', '_lamp', '_car', '_person', '_foliage_tree'):
        if hasattr(module, name): setattr(module, name, nothing)

# Who is kept, and the part of the model that is the building itself, without what stood
# around it: x from and to, y from (the front) and to, z from.
# A Catedral da Sé sai de art/marcos/src/se.py, o Theatro Municipal de art/marcos/src/theatro.py
# e o Terminal Bandeira de art/marcos/src/bandeira.py.
WHO = {'mosteiro': (historico.mosteiro, -33, 33, -13, 40), 'patio': (historico.patio, -33, 33, -24.2, 40),
       'masp': (paulista.masp, -38, 38, -14.6, 14.6), 'fiesp': (paulista.fiesp, -36, 36, -21, 30), 'nacional': (paulista.nacional, -39, 39, -33, 33),
       'copan': (paulista.copan, -39, 39, -24, 24), 'italia': (paulista.italia, -29, 29, -22.5, 24),
       'mercadao': (centro.mercadao, -32.5, 32.5, -29.5, 30), 'martinelli': (centro.martinelli, -26, 26, -29.6, 30), 'altino': (centro.altino, -23, 23, -29, 30),
       'rock': (centro.rock, -27, 27, -29.2, 30), 'luz': (centro.luz, -35, 35, -28.5, 30), 'pinacoteca': (centro.pinacoteca, -33, 33, -29.7, 30),
       'terminal': (centro.terminal, -30, 30, -30, 30), 'bandeira': (bairros.bandeira, -39, 39, -35, 35),
       'imposto': (bairros.imposto, -11.2, 11.2, -17, -14.45)}

def solid(g, x0, x1, y0, y1):
    """Every face as [points, colour, glass], without the slab that it stood on."""
    at = 0
    for f, mat in zip(g.faces, g.mats):
        c = tuple(g.colors[at:at + 3]); at += 4 * len(f)
        pts = [g.verts[i] for i in f]
        x, y = (sum(p[k] for p in pts) / len(pts) for k in (0, 1))
        if max(p[2] for p in pts) > .3 and x0 <= x <= x1 and y0 <= y <= y1: yield pts, c, int(mat == 1)

def cut(pts):
    if len(pts) == 3: return [(0, 1, 2)]
    out = [tuple(t) for t in tessellate_polygon([[Vector(p) for p in pts]])]
    # The same way round as the outline.
    whole = normal_of(pts)
    return [t if normal_of([pts[i] for i in t]).dot(whole) > 0 else t[::-1] for t in out]

def normal_of(pts):
    n = Vector((0, 0, 0))
    for a, b in zip(pts, list(pts[1:]) + [pts[0]]): n += Vector(a).cross(Vector(b))
    return n

def display(v): return v * 12.92 if v <= .0031308 else 1.055 * v ** (1 / 2.4) - .055

def write(name, g, *part):
    points, index, tris, tones, inks = [], {}, [], {}, []
    for pts, c, mat in solid(g, *part):
        tone = tones.setdefault((''.join('%02x' % round(255 * display(v)) for v in c), mat), len(tones))
        for t in cut(pts):
            for i in t:
                x, y, z = pts[i]
                key = (round(x, 2), round(z, 2), round(-y, 2))
                if key not in index: index[key] = len(points) // 3; points.extend(key)
                tris.append(index[key])
            inks.append(tone)
    box = [[f(points[k::3]) for k in range(3)] for f in (min, max)]
    (HERE.parent / (name + '.json')).write_text(json.dumps({'points': points, 'triangles': tris, 'tones': inks, 'palette': [[c, m] for c, m in tones]}, separators=(',', ':')))
    print('MARCO', name, box, 'triangles', len(inks))

if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    for name, (build, *part) in WHO.items():
        if args and name not in args: continue
        g = Mesh(); build(g); write(name, g, *part)
