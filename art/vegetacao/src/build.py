# Prepares the models of Quaternius' Stylized Nature MegaKit (Standard, CC0) that the
# game uses. Thin trees come out already cut in three pieces; thick trees, bushes,
# grass and flowers come out whole. Also draws the cards of the trees for far away.
#
# Blender -b --factory-startup -P art/vegetacao/src/build.py -- <unzipped kit>
# then: tools/godot --headless -s tools/flora.gd
#
# Writes build/flora/models.json and art/vegetacao/tex/.
import bpy, bmesh, json, math, os, shutil, sys
from mathutils import Vector

kit = sys.argv[sys.argv.index("--") + 1]
root = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../.."))
textures = os.path.join(root, "art/vegetacao/tex")
work = os.path.join(root, "build/flora")
os.makedirs(textures, exist_ok=True)
os.makedirs(work, exist_ok=True)

# Model of the kit, tallest and widest it may be in metres, shade of its leaves.
THIN = [("CommonTree_1", 5.9, 3.3, 1.00), ("CommonTree_2", 5.6, 3.2, 0.86),
        ("CommonTree_3", 6.0, 3.0, 0.94), ("CommonTree_4", 5.8, 2.8, 1.10),
        ("CommonTree_5", 5.3, 3.2, 0.80)]
THICK = [("TwistedTree_5", 10.5, 8.5, 0.82), ("TwistedTree_3", 9.6, 8.0, 0.96)]
SMALL = [("bush", "Bush_Common", 1.0, 1.5), ("bloom", "Bush_Common_Flowers", 0.95, 1.4),
         ("grass", "Grass_Common_Short", 0.32, 0.6), ("flower", "Flower_3_Group", 0.5, 0.6)]
# Which picture a material of the kit is drawn with, and whether it is foliage.
SHEETS = {"Bark_NormalTree": ("bark", 0), "Bark_TwistedTree": ("bark_thick", 0),
          "Leaves_NormalTree": ("leaves", 1), "Leaves_TwistedTree": ("leaves", 1),
          "Flowers": ("flowers", 1), "Grass": ("grass", 1), "Leaves": ("plants", 1)}
PICTURES = {"bark": ("Bark_NormalTree.png", 512), "bark_thick": ("Bark_TwistedTree.png", 512),
            "leaves": ("Leaves_NormalTree_C.png", 512), "flowers": ("Flowers.png", 256),
            "grass": ("Grass.png", 256), "plants": ("Leaves.png", 512)}

for name, (source, side) in PICTURES.items():
    image = bpy.data.images.load(os.path.join(kit, "glTF", source))
    image.scale(side, side)
    image.filepath_raw = os.path.join(textures, name + ".png")
    image.file_format = "PNG"
    image.save()
shutil.copy(os.path.join(kit, "License_Standard.txt"), os.path.join(textures, "../LICENSE.txt"))


def load(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(kit, "glTF", name + ".gltf"))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    out = []
    for o in meshes:
        o.data.transform(o.matrix_world)
        for index, material in enumerate(o.data.materials):
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != index], context="FACES")
            bmesh.ops.triangulate(bm, faces=bm.faces)
            if len(bm.faces):
                out.append((material.name.split(".")[0], bm))
    return out


def fit(parts, height, width):
    points = [v.co for _, bm in parts for v in bm.verts]
    low = min(p.z for p in points)
    tall = max(p.z for p in points) - low
    broad = max(max(p.x for p in points) - min(p.x for p in points),
                max(p.y for p in points) - min(p.y for p in points))
    scale = min(height / tall, width / broad)
    # The foot of the trunk, not the middle of the crown, stays where the tree stands.
    foot = [p for p in points if p.z < low + tall * 0.03]
    middle = Vector((sum(p.x for p in foot) / len(foot), sum(p.y for p in foot) / len(foot), low))
    for _, bm in parts:
        for v in bm.verts:
            v.co = (v.co - middle) * scale
    return tall * scale


def thin_out(bm, most):
    if len(bm.faces) <= most:
        return bm
    # The file of the kit splits the corners along the seams: joined first, or the
    # thinning tears holes there.
    bm = bm.copy()
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    mesh = bpy.data.meshes.new("m")
    bm.to_mesh(mesh)
    o = bpy.data.objects.new("o", mesh)
    bpy.context.scene.collection.objects.link(o)
    modifier = o.modifiers.new("d", "DECIMATE")
    modifier.ratio = most / len(bm.faces)
    graph = bpy.context.evaluated_depsgraph_get()
    result = bmesh.new()
    result.from_object(o, graph)
    bmesh.ops.triangulate(result, faces=result.faces)
    return result


def cut(bm, low, high):
    """The part of a trunk between two heights, closed where it was cut."""
    piece = bm.copy()
    for height, keep_above in ((low, True), (high, False)):
        if height is None:
            continue
        geometry = piece.verts[:] + piece.edges[:] + piece.faces[:]
        bmesh.ops.bisect_plane(piece, geom=geometry, plane_co=(0, 0, height), plane_no=(0, 0, 1),
                               clear_inner=keep_above, clear_outer=not keep_above)
        rim = [e for e in piece.edges if e.is_boundary and all(abs(v.co.z - height) < 1e-4 for v in e.verts)]
        if rim:
            bmesh.ops.holes_fill(piece, edges=rim)
    bmesh.ops.triangulate(piece, faces=piece.faces)
    return piece


def leaf_cards(bm):
    """Faces that hang together: a card of leaves is never torn in two."""
    seen = set()
    for first in bm.faces:
        if first in seen:
            continue
        group, todo = [], [first]
        seen.add(first)
        while todo:
            face = todo.pop()
            group.append(face)
            for vertex in face.verts:
                for other in vertex.link_faces:
                    if other not in seen:
                        seen.add(other)
                        todo.append(other)
        yield group


def arrays(chunks, height, shade, centre):
    """Per sheet: flat lists for Godot, with Y up and clockwise front faces.
    Colour: foliage, shade of the leaves, how much the wind moves it."""
    out = {}
    for sheet, leaf, bm, faces in chunks:
        layer = bm.loops.layers.uv.active
        bm.normal_update()
        data = out.setdefault(sheet, {"v": [], "n": [], "u": [], "c": []})
        for face in faces:
            loops = list(face.loops)
            for loop in (loops[0], loops[2], loops[1]):
                p = loop.vert.co
                n = loop.vert.normal if leaf or face.smooth else face.normal
                if leaf:
                    # Leaves are lit as a crown, not card by card.
                    round_ = Vector((p.x, p.y, (p.z - height * 0.68) * 1.3))
                    n = (round_.normalized() * 0.75 + Vector((0, 0, 0.35))).normalized()
                uv = loop[layer].uv
                sway = max(0.0, p.z / height - 0.25) if leaf else max(0.0, p.z / height - 0.6) * 0.3
                data["v"] += [round(p.x - centre.x, 4), round(p.z - centre.z, 4), round(-(p.y - centre.y), 4)]
                data["n"] += [round(n.x, 3), round(n.z, 3), round(-n.y, 3)]
                data["u"] += [round(uv.x, 4), round(1 - uv.y, 4)]
                data["c"] += [leaf, round(shade / 1.25, 3), round(min(1.0, sway), 3), 1]
    return out


def bounds(chunks):
    points = [v.co for _, _, _, faces in chunks for f in faces for v in f.verts]
    low = Vector([min(p[i] for p in points) for i in range(3)])
    high = Vector([max(p[i] for p in points) for i in range(3)])
    return low, high


def tree(name, height, width, shade, pieces):
    parts = load(name)
    height = fit(parts, height, width)
    trunk = [(s, bm) for s, bm in parts if not SHEETS[s][1]]
    crown = [(s, bm) for s, bm in parts if SHEETS[s][1]]
    trunk = [(s, thin_out(bm, 1100 if pieces else 1200)) for s, bm in trunk]
    low = [v.co for _, bm in trunk for v in bm.verts if 0.6 < v.co.z < 1.4]
    radius = sum(math.hypot(p.x, p.y) for p in low) / max(1, len(low))
    cuts = [None, height * 0.3, height * 0.62, None] if pieces else [None, None]
    split = [[] for _ in range(len(cuts) - 1)]
    # Cards of leaves that a crown does without: more in the denser ones of thick trunk.
    spare = 4 if not pieces else 8
    for i in range(len(split)):
        for sheet, bm in trunk:
            piece = cut(bm, cuts[i], cuts[i + 1]) if pieces else bm
            split[i].append((SHEETS[sheet][0], 0, piece, list(piece.faces)))
    for sheet, bm in crown:
        groups = [[] for _ in split]
        for number, card in enumerate(leaf_cards(bm)):
            if number % spare == spare - 1:
                continue
            z = sum(f.calc_center_median().z for f in card) / len(card)
            index = 0 if not pieces else (1 if z < height * 0.66 else 2)
            groups[index] += card
        for i, faces in enumerate(groups):
            if faces:
                split[i].append((SHEETS[sheet][0], 1, bm, faces))
    # A crown of thick trunk is as wide as it is dense: a quarter of its cards are spare.
    out = {"height": round(height, 3), "radius": round(radius, 3), "parts": []}
    spread = [v.co for _, bm in crown + trunk for v in bm.verts]
    out["wide"] = round(2 * max(max(abs(p.x), abs(p.y)) for p in spread), 3)
    for chunks in split:
        low_, high_ = bounds(chunks)
        middle = (low_ + high_) / 2
        size = high_ - low_
        out["parts"].append({"center": [round(middle.x, 4), round(middle.z, 4), round(-middle.y, 4)],
                             "size": [round(size.x, 3), round(size.z, 3), round(size.y, 3)],
                             "surfaces": arrays(chunks, height, shade, middle)})
    return out, [c for chunks in split for c in chunks]


def card(chunks, wide, height, shade, path):
    """A picture of the whole tree from the front, lit softly from above."""
    scene = bpy.context.scene
    for o in list(scene.collection.objects):
        bpy.data.objects.remove(o)
    for sheet, leaf, bm, faces in chunks:
        piece = bm.copy()
        piece.faces.ensure_lookup_table()
        bm.faces.index_update()
        keep = {f.index for f in faces}
        bmesh.ops.delete(piece, geom=[f for i, f in enumerate(piece.faces) if i not in keep], context="FACES")
        mesh = bpy.data.meshes.new("m")
        piece.to_mesh(mesh)
        material = bpy.data.materials.new("m")
        material.use_nodes = True
        nodes, links = material.node_tree.nodes, material.node_tree.links
        nodes.clear()
        picture = nodes.new("ShaderNodeTexImage")
        picture.image = bpy.data.images.load(os.path.join(textures, sheet + ".png"), check_existing=True)
        tint = nodes.new("ShaderNodeVectorMath")
        tint.operation = "SCALE"
        tint.inputs["Scale"].default_value = shade if leaf else 1.0
        light = nodes.new("ShaderNodeEmission")
        clear = nodes.new("ShaderNodeBsdfTransparent")
        mix = nodes.new("ShaderNodeMixShader")
        cutout = nodes.new("ShaderNodeMath")
        cutout.operation = "GREATER_THAN"
        cutout.inputs[1].default_value = 0.4
        end = nodes.new("ShaderNodeOutputMaterial")
        links.new(picture.outputs["Color"], tint.inputs[0])
        links.new(tint.outputs[0], light.inputs["Color"])
        links.new(picture.outputs["Alpha"], cutout.inputs[0])
        links.new(cutout.outputs[0], mix.inputs["Fac"])
        links.new(clear.outputs[0], mix.inputs[1])
        links.new(light.outputs[0], mix.inputs[2])
        links.new(mix.outputs[0], end.inputs["Surface"])
        mesh.materials.clear()
        mesh.materials.append(material)
        for polygon in mesh.polygons:
            polygon.material_index = 0
        scene.collection.objects.link(bpy.data.objects.new("o", mesh))
    camera = bpy.data.cameras.new("c")
    camera.type = "ORTHO"
    camera.ortho_scale = max(wide, height)
    eye = bpy.data.objects.new("c", camera)
    scene.collection.objects.link(eye)
    eye.location = (0, -60, height / 2)
    eye.rotation_euler = (math.radians(90), 0, 0)
    scene.camera = eye
    scene.view_settings.view_transform = "Standard"
    scene.render.film_transparent = True
    scene.render.resolution_x = max(8, round(384 * min(1.0, wide / height)))
    scene.render.resolution_y = max(8, round(384 * min(1.0, height / wide)))
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


models = {"thin": [], "thick": [], "small": {}}
for kind, table, pieces in (("thin", THIN, True), ("thick", THICK, False)):
    for i, (name, height, width, shade) in enumerate(table):
        out, chunks = tree(name, height, width, shade, pieces)
        path = os.path.join(work, "%s%d.png" % (kind, i))
        card(chunks, out["wide"], out["height"], shade, path)
        models[kind].append(out)
        print("TREE", kind, name, out["height"], out["wide"], out["radius"],
              [sum(len(s["v"]) // 9 for s in p["surfaces"].values()) for p in out["parts"]])

for key, name, height, width in SMALL:
    parts = load(name)
    height = fit(parts, height, width)
    chunks = []
    for s, bm in parts:
        # A bush is a ball of cards: it stays full with two out of three.
        cards = list(leaf_cards(bm))
        if key in ("bush", "bloom") and SHEETS[s][0] == "leaves":
            cards = [c for i, c in enumerate(cards) if i % 3 != 2]
        chunks.append((SHEETS[s][0], 1, bm, [f for c in cards for f in c]))
    models["small"][key] = {"height": round(height, 3), "surfaces": arrays(chunks, height, 0.95, Vector())}
    print("SMALL", key, height, sum(len(f) for _, _, _, f in chunks))

# The cards side by side in one picture, each in a column of the same size.
bpy.ops.wm.read_factory_settings(use_empty=True)
COLUMN = 384
names = ["thin%d" % i for i in range(len(THIN))] + ["thick%d" % i for i in range(len(THICK))]
atlas = bpy.data.images.new("atlas", COLUMN * len(names), COLUMN, alpha=True)
pixels = [0.0] * (COLUMN * len(names) * COLUMN * 4)
for column, name in enumerate(names):
    image = bpy.data.images.load(os.path.join(work, name + ".png"))
    w, h = image.size
    own = list(image.pixels)
    for y in range(h):
        start = (y * COLUMN * len(names) + column * COLUMN + (COLUMN - w) // 2) * 4
        pixels[start:start + w * 4] = own[y * w * 4:(y + 1) * w * 4]
atlas.pixels = pixels
atlas.filepath_raw = os.path.join(textures, "cards.png")
atlas.file_format = "PNG"
atlas.save()
models["columns"] = len(names)

with open(os.path.join(work, "models.json"), "w") as out:
    json.dump(models, out, separators=(",", ":"))
