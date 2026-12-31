"""Builds the modular characters in Blender: six bodies, loose hairstyles and clothes, and skin tones.

blender --background --python art/gente/src/modular.py -- build/vroid/vrm build/personagens

Writes personagens.blend and three preview pictures to the output folder. The game does not read
the .blend: the cast it draws comes from vroid.py, which calls compose() here for the MIXES. The sources are the
VRM files that VRoid Studio exported: the two bare adult bases, the boy and girl of the cast for
the children (always dressed) and the rest of the cast only for their hair and clothes. A garment
fits the bodies of its own sex.
"""
import bpy, os, sys, shutil, glob, math, bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

SRC = OUT = ""
# The skin tones the game already uses (cast.py, SKINS).
SKINS = ["f0c4a0", "dfa67d", "c78a60", "a66d47", "845233", "633d28"]
# The tone VRoid painted the textures in: tinting is relative to it.
PAINTED = (0.980, 0.922, 0.871)
FRONT = 1  # The models face +Y.

def load(name, tag):
    """Imports one VRM and returns its armature and meshes, renamed after tag."""
    link = os.path.join(bpy.app.tempdir, tag + ".glb")
    shutil.copy(os.path.join(SRC, name + ".vrm"), link)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=link)
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    meshes = []
    for o in new:
        if o.type == "MESH" and not o.name.startswith("Icosphere"):
            meshes.append(o)
        elif o is not arm and o.type == "MESH":
            bpy.data.objects.remove(o)
    for o in meshes:
        o.name = tag + "_" + o.name.split(".")[0]
        if o.data.shape_keys:
            o.shape_key_clear()
    arm.name = tag
    return arm, meshes

def bone(arm, name):
    return arm.matrix_world @ arm.data.bones[name].head_local

def is_hair(material):
    return "HAIR" in material.name and "Brow" not in material.name

def cut_faces(ob, keep):
    """Removes the faces whose material fails keep()."""
    slots = {i for i, m in enumerate(ob.data.materials) if not keep(m)}
    if not slots:
        return
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in slots], context="FACES")
    bm.to_mesh(ob.data)
    bm.free()

def face_width(meshes):
    face = next(o for o in meshes if o.name.endswith("_Face"))
    xs = [v.co.x for v in face.data.vertices]
    return max(xs) - min(xs)

def weights(ob, v):
    return [(ob.vertex_groups[g.group].name, g.weight) for g in v.groups if g.weight > 1e-4]

# ---------------------------------------------------------------- bodies

def enlarge_head(arm, meshes, factor):
    pivot = arm.data.bones["J_Bip_C_Head"].head_local
    for ob in meshes:
        for v in ob.data.vertices:
            all_w = weights(ob, v)
            total = sum(w for _, w in all_w) or 1
            head = sum(w for n, w in all_w if n == "J_Bip_C_Head" or "Hair" in n or "FaceEye" in n) / total
            if head > 0:
                v.co = v.co.lerp(pivot + (v.co - pivot) * factor, head)

# Bone -> (growth in x, growth in y, extra belly) for the trunk, growth around the bone for limbs.
TRUNK = {"J_Bip_C_Hips": (1.45, 1.50, .040), "J_Bip_C_Spine": (1.68, 1.78, .080),
         "J_Bip_C_Chest": (1.42, 1.52, .045), "J_Bip_C_UpperChest": (1.24, 1.36, 0),
         "J_Bip_C_Neck": (1.28, 1.24, 0), "J_Bip_C_Head": (1.09, 1.04, 0)}
LIMBS = {"UpperArm": ("LowerArm", 1.55), "LowerArm": ("Hand", 1.28),
         "UpperLeg": ("LowerLeg", 1.34), "LowerLeg": ("Foot", 1.24)}

def widen(arm, meshes):
    """Makes an overweight body out of an adult one, blending by the skin weights."""
    heads = {b.name: b.head_local.copy() for b in arm.data.bones}
    for ob in meshes:
        for v in ob.data.vertices:
            move, total = Vector(), 0
            for name, w in weights(ob, v):
                total += w
                side = name[6:7]
                part = name[8:]
                if name in TRUNK:
                    fx, fy, belly = TRUNK[name]
                    centre = heads[name]
                    d = Vector((v.co.x * (fx - 1), (v.co.y - centre.y) * (fy - 1), 0))
                    if (v.co.y - centre.y) * FRONT > 0:
                        d.y += belly * FRONT * max(0, 1 - abs(v.co.x) / .16)
                elif part in LIMBS and side in "LR":
                    child, factor = LIMBS[part]
                    a, b = heads[name], heads["J_Bip_%s_%s" % (side, child)]
                    axis = (b - a).normalized()
                    on_axis = a + axis * (v.co - a).dot(axis)
                    d = (v.co - on_axis) * (factor - 1)
                else:
                    continue
                move += d * w
            if total:
                v.co += move / total

def body(name, tag, height=None, head=1.0, fat=False):
    arm, meshes = load(name, tag)
    # Hair goes to the loose pieces; what is left is the bare scalp.
    for o in list(meshes):
        if o.name.endswith("_Hair"):
            meshes.remove(o)
            bpy.data.objects.remove(o)
        else:
            cut_faces(o, lambda m: not is_hair(m))
    width = face_width(meshes)
    if head != 1.0:
        enlarge_head(arm, meshes, head)
    if fat:
        widen(arm, meshes)
    if height:
        top = max(v.co.z for o in meshes for v in o.data.vertices)
        arm.scale = (height / top,) * 3
    bpy.context.view_layer.update()
    return dict(arm=arm, meshes=meshes, face=width * head * (1.05 if fat else 1))

# ---------------------------------------------------------------- hair

def take_hair(name, seen):
    """The hairstyle of one VRM as a rigid piece whose origin is the head bone."""
    arm, meshes = load(name, "src_" + name)
    hair = next((o for o in meshes if o.name.endswith("_Hair")), None)
    result = None
    if hair:
        key = len(hair.data.vertices)
        if key not in seen:
            seen.add(key)
            head = bone(arm, "J_Bip_C_Head")
            width = face_width(meshes)
            # The scalp layer that VRoid keeps with the body belongs to the hairstyle.
            parts = [hair]
            for o in meshes:
                if o.name.endswith("_Body") and any(is_hair(m) for m in o.data.materials):
                    cut_faces(o, is_hair)
                    bm = bmesh.new()
                    bm.from_mesh(o.data)
                    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
                    bm.to_mesh(o.data)
                    bm.free()
                    parts.append(o)
            for o in parts:
                m = o.matrix_world.copy()
                o.parent = None
                o.modifiers.clear()
                o.data.transform(m)
                o.matrix_world.identity()
                o.vertex_groups.clear()
            bpy.ops.object.select_all(action="DESELECT")
            for o in parts:
                o.select_set(True)
            bpy.context.view_layer.objects.active = hair
            if len(parts) > 1:
                bpy.ops.object.join()
            hair.data.transform(Matrix.Translation(-head))
            result = dict(ob=hair, face=width, source=name)
            meshes = [o for o in bpy.data.objects if o.name.startswith("src_" + name + "_")]
    for o in meshes:
        if result is None or o != result["ob"]:
            bpy.data.objects.remove(o)
    bpy.data.objects.remove(arm)
    return result

def wear(hair, who, tag, offset=Vector()):
    """Puts a copy of a hairstyle on a body, sized to its head."""
    ob = hair["ob"].copy()
    ob.name = tag
    ob.hide_render = ob.hide_viewport = False
    bpy.context.scene.collection.objects.link(ob)
    arm = who["arm"]
    head = bone(arm, "J_Bip_C_Head")
    size = who["face"] / hair["face"] * arm.scale.x
    ob.scale = (size,) * 3
    ob.location = head
    bpy.context.view_layer.update()
    world = ob.matrix_world.copy()
    ob.parent, ob.parent_type, ob.parent_bone = arm, "BONE", "J_Bip_C_Head"
    bpy.context.view_layer.update()
    ob.matrix_world = world
    return ob

# ---------------------------------------------------------------- clothes

CLOTHES = (("Onepiece", "conjunto"), ("Bottoms", "baixo"), ("Shoes", "sapato"), ("Tops", "cima"), ("Accessory", "cima"))

def category(material):
    if "CLOTH" not in material.name:
        return None
    return next((kind for key, kind in CLOTHES if key in material.name), None)

def signature(ob):
    """Tells garments apart: the same cut in another print is another garment."""
    total = 0.0
    for m in ob.data.materials:
        tex = next((n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image), None)
        if tex and category(m):
            total += sum(tex.pixels[i] for i in range(0, len(tex.pixels), 40009))
    return len(ob.data.vertices), round(total, 1)

def take_clothes(name, seen, store):
    """The garments of one VRM, with the skeleton they were cut for."""
    arm, meshes = load(name, "src_" + name)
    source = next(o for o in meshes if o.name.endswith("_Body"))
    heads = {b.name: b.head_local.copy() for b in arm.data.bones}
    parents = {b.name: (b.parent.name if b.parent else None) for b in arm.data.bones}
    sex = "f" if heads["J_Bip_C_Head"].z < 1.45 else "m"
    found = {category(m) for m in source.data.materials} - {None}
    for kind in sorted(found):
        ob = source.copy()
        ob.data = source.data.copy()
        bpy.context.scene.collection.objects.link(ob)
        cut_faces(ob, lambda m: category(m) == kind)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bm.to_mesh(ob.data)
        bm.free()
        key = (kind, sex, *signature(ob))
        if not ob.data.vertices or key in seen:
            bpy.data.objects.remove(ob)
            continue
        seen.add(key)
        skin = [weights(ob, v) for v in ob.data.vertices]
        ob.parent = None
        ob.modifiers.clear()
        ob.vertex_groups.clear()
        ob.name = "roupa_%s_%s_%02d" % (kind, "fem" if sex == "f" else "masc", 1 + sum(1 for g in store if g["kind"] == kind and g["sex"] == sex))
        ob.hide_render = True
        print("CLOTH", ob.name, "from", name)
        store.append(dict(ob=ob, kind=kind, sex=sex, skin=skin, heads=heads, parents=parents))
    for o in meshes:
        bpy.data.objects.remove(o)
    bpy.data.objects.remove(arm)

def dress(garment, who, tag, fat):
    """A copy of a garment fitted to a body: each vertex follows its bones to their new places."""
    arm = who["arm"]
    heads = {b.name: b.head_local.copy() for b in arm.data.bones}
    ratio = heads["J_Bip_C_Head"].z / garment["heads"]["J_Bip_C_Head"].z
    ob = garment["ob"].copy()
    ob.data = garment["ob"].data.copy()
    ob.name = tag
    ob.hide_render = ob.hide_viewport = False
    bpy.context.scene.collection.objects.link(ob)
    groups = {}
    # One direction for all the vertices that share a place, or the seams would open.
    spot = [tuple(round(c, 4) for c in v.co) for v in ob.data.vertices]
    shared = {}
    for key, n in zip(spot, ob.data.vertex_normals):
        shared[key] = shared.get(key, Vector()) + n.vector
    normals = [shared[key].normalized() for key in spot]
    for v, pull, normal in zip(ob.data.vertices, garment["skin"], normals):
        place, total, bound = Vector(), 0, {}
        for name, w in pull:
            while name and name not in heads:
                name = garment["parents"][name]
            if name:
                place += (heads[name] + (v.co - garment["heads"][name]) * ratio) * w
                bound[name] = bound.get(name, 0) + w
                total += w
        if total:
            v.co = place / total + normal * {"cima": .011, "conjunto": .009}.get(garment["kind"], .004)
        for name, w in bound.items():
            if name not in groups:
                groups[name] = ob.vertex_groups.new(name=name)
            groups[name].add([v.index], w, "REPLACE")
    if fat:
        widen(arm, [ob])
    ob.parent = arm
    ob.matrix_parent_inverse.identity()
    ob.matrix_basis.identity()
    ob.modifiers.new("Armature", "ARMATURE").object = arm
    return ob

def hide_covered(body_ob, garments):
    """Removes the skin under the clothes, so that it cannot show through them."""
    points, faces = [], []
    for g in garments:
        start = len(points)
        points += [v.co.copy() for v in g.data.vertices]
        faces += [[start + i for i in f.vertices] for f in g.data.polygons]
    tree = BVHTree.FromPolygons(points, faces)
    body_ob.data = body_ob.data.copy()
    normals = [n.vector.copy() for n in body_ob.data.vertex_normals]
    under = {v.index for v, n in zip(body_ob.data.vertices, normals) if tree.ray_cast(v.co - n * .03, n, .09)[0]}
    skin = {i for i, m in enumerate(body_ob.data.materials) if "SKIN" in m.name}
    bm = bmesh.new()
    bm.from_mesh(body_ob.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in skin and all(v.index in under for v in f.verts)], context="FACES")
    bm.to_mesh(body_ob.data)
    bm.free()

def bounds(points):
    points = list(points)
    return min(p.z for p in points), max(p.z for p in points), max(abs(p.x) for p in points)

def covers(new, body_ob, kind):
    """A child's skin was cut away under its own clothes: a new garment must cover as much."""
    slots = {i for i, m in enumerate(body_ob.data.materials) if category(m) == kind}
    old = [body_ob.data.vertices[i].co for f in body_ob.data.polygons if f.material_index in slots for i in f.vertices]
    if not old:
        return True
    low, high, wide = bounds(old)
    new_low, new_high, new_wide = bounds(v.co for v in new.data.vertices)
    return new_low <= low + .02 and new_high >= high - .03 and (kind != "cima" or new_wide >= wide * .95)

def outfit(wardrobe, who, name, meshes, turn, tag):
    """Dresses one example and returns the garments put on it."""
    child = name.startswith("men")
    sex = "f" if name.startswith(("mulher", "menina")) else "m"
    body_ob = next(o for o in meshes if "_Body" in o.name)
    mine = lambda kind: [g for g in wardrobe if g["kind"] == kind and g["sex"] == sex]
    kinds = ["cima", "baixo", "sapato"]
    if sex == "f" and not child and mine("conjunto") and turn % 4 == 3:
        kinds = ["conjunto", "sapato"]
    worn = {}
    for n, kind in enumerate(kinds):
        # A top that comes down to the shins is a dress: nothing goes under it.
        if kind == "baixo" and "cima" in worn and bounds(v.co for v in worn["cima"].data.vertices)[0] < .65 * who["arm"].data.bones["J_Bip_C_Head"].head_local.z / 1.5:
            continue
        choices = mine(kind)
        for step in range(len(choices)):
            piece = dress(choices[(turn * (n + 2) + n + step) % len(choices)], who, "%s_%s" % (tag, kind), name.endswith(("gordo", "gorda")))
            if not child or covers(piece, body_ob, kind):
                worn[kind] = piece
                break
            bpy.data.objects.remove(piece)
    if child:
        body_ob.data = body_ob.data.copy()
        dressed = {"cima", "baixo"} if "cima" in worn and "baixo" not in worn else set()
        cut_faces(body_ob, lambda m: category(m) not in set(worn) | dressed)
    if worn:
        hide_covered(body_ob, [g for k, g in worn.items() if k != "sapato"])
    return list(worn.values())

# ---------------------------------------------------------------- skin

def linear(c):
    return c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4

TONED = {}

def toned(mat, tone):
    """A copy of a skin material tinted to one of the game's tones."""
    key = (mat.name, tone)
    if key in TONED:
        return TONED[key]
    new = mat.copy()
    new.name = "pele_%d_%s" % (tone + 1, mat.name.split("_00_")[0][-9:] + mat.name.split("_00_")[-1][:12])
    tint = [linear(int(SKINS[tone][i:i + 2], 16) / 255) / linear(PAINTED[n]) for n, i in enumerate((0, 2, 4))]
    tree = new.node_tree
    tex = next(n for n in tree.nodes if n.type == "TEX_IMAGE" and n.image)
    mix = tree.nodes.new("ShaderNodeMix")
    mix.data_type, mix.blend_type, mix.clamp_result = "RGBA", "MULTIPLY", False
    mix.inputs["Factor"].default_value = 1
    mix.inputs["B"].default_value = (*tint, 1)
    targets = [l.to_socket for l in tex.outputs["Color"].links]
    tree.links.new(tex.outputs["Color"], mix.inputs["A"])
    for socket in targets:
        tree.links.new(mix.outputs["Result"], socket)
    TONED[key] = new
    return new

def paint_skin(who, tone):
    for ob in who["meshes"]:
        for slot in ob.material_slots:
            m = slot.material
            if m and ("Body_00_SKIN" in m.name or "Face_00_SKIN" in m.name):
                slot.material = toned(m, tone)

# ---------------------------------------------------------------- scene

def collection(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c

def move(objects, to):
    for o in objects:
        for c in list(o.users_collection):
            c.objects.unlink(o)
        to.objects.link(o)

def shoot(path, shown, width, height, scale, at):
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            o.hide_render = o not in shown
    cam = bpy.context.scene.camera
    cam.data.ortho_scale = scale
    cam.location = (at[0], 20 * FRONT, at[1])
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = width, height
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)

def main():
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene

    bodies = [
        ("homem", body("trampo_base_homem", "homem")),
        ("mulher", body("trampo_base_mulher", "mulher")),
        ("menino", body("trampo_boy", "menino", height=1.30, head=1.20)),
        ("menina", body("trampo_girl", "menina", height=1.25, head=1.22)),
        ("homem_gordo", body("trampo_base_homem", "homem_gordo", fat=True)),
        ("mulher_gorda", body("trampo_base_mulher", "mulher_gorda", fat=True)),
    ]
    seen, hairs, cut, wardrobe = set(), [], set(), []
    for path in sorted(glob.glob(SRC + "/*.vrm")):
        name = os.path.splitext(os.path.basename(path))[0]
        if "base" in name:
            continue
        piece = take_hair(name, seen)
        if piece:
            piece["ob"].name = "cabelo_%02d" % (len(hairs) + 1)
            print("HAIR", piece["ob"].name, "from", name)
            hairs.append(piece)
        take_clothes(name, cut, wardrobe)

    bodies_c, hairs_c, people_c = collection("Corpos"), collection("Cabelos"), collection("Exemplos")
    for i, (name, who) in enumerate(bodies):
        who["arm"].location.x = -i * 1.35
        move([who["arm"], *who["meshes"]], bodies_c)
        paint_skin(who, 0)
    move([h["ob"] for h in hairs], hairs_c)
    for i, h in enumerate(hairs):
        h["ob"].location = (-(i % 8) * .55, -3, 2.6 - (i // 8) * .9)
    bpy.context.view_layer.update()

    # The wardrobe on the shelf: each garment fitted to the adult base of its sex, and hidden.
    clothes_c = collection("Roupas")
    for g in wardrobe:
        who = bodies[1 if g["sex"] == "f" else 0][1]
        shown = dress(g, who, g["ob"].name + "_pronta", False)
        move([shown], clothes_c)
        shown.hide_viewport = shown.hide_render = True
        move([g["ob"]], clothes_c)
        g["ob"].hide_viewport = True

    # Examples: every body again, dressed, with its own hair and tone, standing behind the bases.
    examples = []
    for i, (name, who) in enumerate(bodies * 2):
        arm = who["arm"].copy()
        arm.name = "exemplo_%02d" % (i + 1)
        people_c.objects.link(arm)
        arm.location = (-(i % 12) * 1.15, -6, 0)
        meshes = []
        for m in who["meshes"]:
            c = m.copy()
            c.parent = arm
            for mod in c.modifiers:
                if mod.type == "ARMATURE":
                    mod.object = arm
            people_c.objects.link(c)
            meshes.append(c)
        twin = dict(arm=arm, meshes=meshes, face=who["face"])
        bpy.context.view_layer.update()
        # The painted tone is put back before tinting, so that tints do not stack.
        base = {toned_mat: key[0] for key, toned_mat in TONED.items()}
        for m in meshes:
            for slot in m.material_slots:
                original = base.get(slot.material)
                if original:
                    slot.link = "OBJECT"
                    slot.material = bpy.data.materials[original]
        paint_skin(twin, (i * 5 + 1) % len(SKINS))
        hair = wear(hairs[(i * 3 + i // 6) % len(hairs)], twin, "cabelo_exemplo_%02d" % (i + 1))
        move([hair], people_c)
        # The first boy and girl stay in their own clothes.
        clothes = [] if name.startswith("men") and i < 6 else outfit(wardrobe, twin, name, meshes, i, arm.name)
        move(clothes, people_c)
        examples.append([*meshes, hair, *clothes])

    # A head for each hairstyle, for the preview only.
    heads, temp = [], collection("Mostruario")
    who = bodies[0][1]
    for i, h in enumerate(hairs):
        arm = who["arm"].copy()
        temp.objects.link(arm)
        arm.location = (-i * .42, -9, 0)
        meshes = []
        for m in who["meshes"]:
            c = m.copy()
            c.parent = arm
            for mod in c.modifiers:
                if mod.type == "ARMATURE":
                    mod.object = arm
            temp.objects.link(c)
            meshes.append(c)
        bpy.context.view_layer.update()
        hair = wear(h, dict(arm=arm, face=who["face"]), "mostra_%02d" % (i + 1))
        move([hair], temp)
        heads.append([arm, *meshes, hair])

    sc.render.engine = "BLENDER_EEVEE"
    sc.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("w")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (.35, .42, .5, 1)
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    eye = bpy.data.objects.new("cam", cam)
    sc.collection.objects.link(eye)
    sc.camera = eye
    eye.rotation_euler = (math.pi / 2, 0, math.pi)

    shoot(OUT + "/corpos.png", [m for _, w in bodies for m in w["meshes"]], 1800, 560, 8.4, (-3.4, .95))
    shoot(OUT + "/cabelos.png", [o for h in heads for o in h[1:]], 1800, 400, .42 * len(hairs), (-.21 * (len(hairs) - 1), 1.52))
    shoot(OUT + "/exemplos.png", [o for e in examples for o in e], 2400, 460, 14.4, (-6.33, .93))
    for h in heads:
        for o in h:
            bpy.data.objects.remove(o)
    bpy.data.collections.remove(temp)

    for o in sc.objects:
        o.hide_render = False
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=OUT + "/personagens.blend", compress=True)
    print("DONE", len(bodies), "bodies", len(hairs), "hairstyles", len(wardrobe), "garments", len(SKINS), "tones")

# ---------------------------------------------------------------- the game's mixes

# People of the game made of loose pieces: (bare base, overweight, hair, top, bottom, shoes).
MIXES = dict(
    bigman=("homem", True, "clerk", "fan", "courier", "courier"),
    bigwoman=("mulher", True, "fanwoman", "student", "student", "student"),
    neighbor=("homem", False, "musician", "uncle", "grandpa", "skater"),
    neighborwoman=("mulher", False, "cook", "wheels", "wheels", "wheels"),
)

def fitted(ob, under, most=.022, least=.014):
    """Holds a shirt close to the body, and always outside of what it covers."""
    points, faces = [], []
    for other in under:
        base = len(points)
        points += [v.co.copy() for v in other.data.vertices]
        faces += [[base + i for i in p.vertices] for p in other.data.polygons]
    tree = BVHTree.FromPolygons(points, faces)
    # Corners that share a place move together.
    keys = [tuple(round(c, 4) for c in v.co) for v in ob.data.vertices]
    spots = {key: v.co.copy() for key, v in zip(keys, ob.data.vertices)}
    near = {key: set() for key in spots}
    for edge in ob.data.edges:
        a, b = [keys[i] for i in edge.vertices]
        if a != b:
            near[a].add(b)
            near[b].add(a)

    def held(place):
            hit, normal, _, far = tree.find_nearest(place)
            if hit is not None:
                outside = (place - hit).dot(normal) > 0
                if not outside and far < .06:
                    place = hit + normal * least
                elif outside and far < least:
                    place = hit + (place - hit).normalized() * least if far > 1e-5 else hit + normal * least
                elif outside and far > most:
                    place = hit + (place - hit) * (most / far)
            return place

    spots = {key: held(place) for key, place in spots.items()}
    for _ in range(6):
        spots = {key: held(place.lerp(sum((spots[k] for k in near[key]), Vector()) / len(near[key]), .5)) if near[key] else place
                 for key, place in spots.items()}
    for key, v in zip(keys, ob.data.vertices):
        v.co = spots[key]

def compose(role, folder):
    """One mix as vroid.py reads a VRM: armature, meshes, humanoid bones and colour factors."""
    global SRC
    from vroid import gltf_json
    SRC = os.path.abspath(folder)
    base, fat, hair_from, *clothes_from = MIXES[role]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    who = body("trampo_base_" + base, role, fat=fat)
    arm, meshes = who["arm"], who["meshes"]
    hair = take_hair("trampo_" + hair_from, set())
    garments = []
    for name, kind in zip(clothes_from, ("cima", "baixo", "sapato")):
        store = []
        take_clothes("trampo_" + name, set(), store)
        garment = next(g for g in store if g["kind"] == kind)
        garments.append(dress(garment, who, "%s_%s" % (role, kind), fat))
        for g in store:
            bpy.data.objects.remove(g["ob"])
    skin = next(o for o in meshes if o.name.endswith("_Body"))
    if fat:
        fitted(garments[0], [skin, garments[1]])
    hide_covered(skin, garments[:2])
    # The hair goes on the head bone, by weight: vroid.py reads vertex groups.
    ob, head = hair["ob"], arm.data.bones["J_Bip_C_Head"].head_local
    size = who["face"] / hair["face"]
    ob.data.transform(Matrix.Translation(head) @ Matrix.Scale(size, 4))
    ob.vertex_groups.new(name="J_Bip_C_Head").add(range(len(ob.data.vertices)), 1, "REPLACE")
    ob.parent = arm
    ob.matrix_parent_inverse.identity()
    ob.matrix_basis.identity()
    ob.modifiers.new("Armature", "ARMATURE").object = arm
    docs = [gltf_json(os.path.join(SRC, n + ".vrm"))["extensions"]["VRM"] for n in
            ["trampo_" + n for n in (hair_from, *clothes_from)] + ["trampo_base_" + base]]
    factors = {m["name"]: m.get("vectorProperties", {}).get("_Color", [1, 1, 1, 1])[:3] for d in docs for m in d["materialProperties"]}
    nodes = gltf_json(os.path.join(SRC, "trampo_base_%s.vrm" % base))["nodes"]
    human = {b["bone"]: nodes[b["node"]]["name"] for b in docs[-1]["humanoid"]["humanBones"]}
    bpy.context.view_layer.update()
    return arm, [*meshes, ob, *garments], human, factors

if __name__ == "__main__":
    SRC, OUT = [os.path.abspath(p) for p in sys.argv[sys.argv.index("--") + 1:]]
    os.makedirs(OUT, exist_ok=True)
    open(os.path.join(OUT, ".gdignore"), "w").close()  # Godot must not import the .blend
    main()
